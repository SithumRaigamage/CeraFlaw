"""Benchmark all YOLO weights in backend/models/ for speed and, optionally, accuracy.

Usage (from ``backend/``):
    PYTHONPATH=. python scripts/benchmark_models.py                      # speed on sample frames
    PYTHONPATH=. python scripts/benchmark_models.py --dataset DATA --split test [--manifest m.csv]

With ``--dataset`` every model is also scored on the same frozen split with
``evaluate_per_tile`` (mAP50, per-tile recall, false reject rate), so models trained on
different data can finally be compared fairly.
"""

from __future__ import annotations

import argparse
import sys
import time
from pathlib import Path

import cv2

from ceraflaw.config import BACKEND_DIR
from ceraflaw.detector import load_classes, yolo_predictor


def emit(text: str = "") -> None:
    sys.stdout.write(text + "\n")


def speed_table(models: list[Path], classes: list[str]) -> None:
    sample_images = sorted((BACKEND_DIR / "tests" / "data").glob("*.jpg"))
    if not sample_images:
        emit("No sample images found in backend/tests/data/")
        return
    frames = [cv2.resize(cv2.imread(str(p)), (1024, 768)) for p in sample_images]
    emit(f"Benchmarking {len(models)} models on {len(frames)} frames...\n")
    emit("| Model | Size (MB) | Avg Inference (ms) | Total Detections | Classes Seen |")
    emit("|---|---:|---:|---:|---|")
    for model_path in models:
        size_mb = model_path.stat().st_size / (1024 * 1024)
        predict = yolo_predictor(model_path, confidence=0.25)
        predict(frames[0])  # warmup
        t0 = time.perf_counter()
        total_dets = 0
        seen: set[str] = set()
        for frame in frames:
            dets = predict(frame)
            total_dets += len(dets)
            for *_, cls in dets:
                idx = int(cls)
                if 0 <= idx < len(classes):
                    seen.add(classes[idx])
        avg_ms = ((time.perf_counter() - t0) / len(frames)) * 1000
        seen_str = ", ".join(sorted(seen)) if seen else "none"
        emit(f"| `{model_path.name}` | {size_mb:.2f} | {avg_ms:.1f} | {total_dets} | {seen_str} |")


def accuracy_table(
    models: list[Path],
    dataset: Path,
    split: str,
    manifest: Path | None,
    group_regex: str | None,
    conf: float,
    frame_size: tuple[int, int] | None = (1024, 768),
    imgsz: int | None = None,
) -> None:
    from scripts.evaluate_per_tile import ImageResult, evaluate, fmt, model_predictions
    from scripts.yolo_dataset import (
        default_classes,
        discover,
        load_manifest,
        read_labels,
        tile_id_for,
    )

    classes = default_classes()
    samples = discover(dataset, None if split == "all" else split)
    rows = load_manifest(manifest)
    size = "native" if frame_size is None else f"{frame_size[0]}x{frame_size[1]}"
    emit(
        f"\nAccuracy on {dataset} split '{split}' ({len(samples)} images, conf {conf}, "
        f"frame {size}, imgsz {imgsz or 'model default'})\n"
    )
    emit("| Model | mAP50 | Tile recall | False reject rate | Threshold for target recall |")
    emit("|---|---:|---:|---:|---:|")
    for model_path in models:
        preds = model_predictions(model_path, [s.image for s in samples], frame_size, imgsz)
        results = [
            ImageResult(
                s.image.name,
                tile_id_for(s.image, dataset, rows, group_regex),
                read_labels(s.label, len(classes)),
                preds[s.image],
            )
            for s in samples
            if s.image in preds
        ]
        ev = evaluate(results, classes, conf)
        emit(
            f"| `{model_path.name}` | {fmt(ev.map50)} | {fmt(ev.at_conf.recall)} | "
            f"{fmt(ev.at_conf.false_reject_rate)} | {ev.recommended_threshold or 'none'} |"
        )


def main(argv: list[str] | None = None) -> None:
    parser = argparse.ArgumentParser(description="Benchmark CeraFlaw model weights")
    parser.add_argument("--models-dir", type=Path, default=BACKEND_DIR / "models")
    parser.add_argument("--dataset", type=Path, help="also score accuracy on this YOLO dataset")
    parser.add_argument("--split", default="test")
    parser.add_argument("--manifest", type=Path)
    parser.add_argument("--group-regex")
    parser.add_argument("--conf", type=float, default=0.25)
    parser.add_argument(
        "--frame-size", default="1024x768", help="resize before inference, WxH or none"
    )
    parser.add_argument("--imgsz", type=int, help="YOLO inference size, e.g. 640 or 1024")
    args = parser.parse_args(argv)

    models = sorted(args.models_dir.glob("*.pt")) + sorted(args.models_dir.glob("*.onnx"))
    classes = load_classes(args.models_dir / "classes.txt")
    speed_table(models, classes)
    if args.dataset:
        from scripts.evaluate_per_tile import parse_size

        accuracy_table(
            models,
            args.dataset,
            args.split,
            args.manifest,
            args.group_regex,
            args.conf,
            parse_size(args.frame_size),
            args.imgsz,
        )


if __name__ == "__main__":
    main()
