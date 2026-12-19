"""Benchmark all YOLO weights in backend/models/ on sample frames."""

from __future__ import annotations

import time

import cv2

from ceraflaw.config import BACKEND_DIR
from ceraflaw.detector import load_classes, yolo_predictor


def main() -> None:
    models_dir = BACKEND_DIR / "models"
    classes = load_classes(models_dir / "classes.txt")
    sample_images = sorted((BACKEND_DIR / "tests" / "data").glob("*.jpg"))
    if not sample_images:
        print("No sample images found in backend/tests/data/")
        return

    frames = [cv2.resize(cv2.imread(str(p)), (1024, 768)) for p in sample_images]
    print(f"Benchmarking {len(list(models_dir.glob('*.pt')))} models on {len(frames)} frames...\n")
    print("| Model | Size (MB) | Avg Inference (ms) | Total Detections | Classes Seen |")
    print("|---|---:|---:|---:|---|")

    for model_path in sorted(models_dir.glob("*.pt")):
        size_mb = model_path.stat().st_size / (1024 * 1024)
        predict = yolo_predictor(model_path, confidence=0.25)
        # warmup
        predict(frames[0])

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
        print(f"| `{model_path.name}` | {size_mb:.2f} | {avg_ms:.1f} | {total_dets} | {seen_str} |")


if __name__ == "__main__":
    main()
