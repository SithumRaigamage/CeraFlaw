"""Per-tile and per-box evaluation of a CeraFlaw model on a frozen test set.

Box metrics (precision, recall, AP50 per class, mAP50) say how well boxes are found. The
release gate is per-tile recall: of the tiles that really have a defect, how many does the
model flag (any detection at the operating threshold sends a tile to REVIEW or FAIL)? A tile
can be several images (views or frames); group them with a manifest ``tile_id`` column or a
``--group-regex`` with a ``tile`` group. Without either, each image is one tile.

Usage (from ``backend/``):
    # run a model (Ultralytics needed):
    PYTHONPATH=. python scripts/evaluate_per_tile.py DATASET --split test --model models/model_n.pt
    # or score saved predictions (YOLO txt with confidence: "cls cx cy w h conf"):
    PYTHONPATH=. python scripts/evaluate_per_tile.py DATASET --split test --predictions runs/pred/labels

Exits 1 with ``--fail-under`` when mAP50 or any per-tile recall is below target.

AP here is all-point interpolated VOC-style AP at IoU 0.5, a cross-check. Quote the official
mAP50 from ``yolo detect val`` on the same split; the two normally agree within ~0.01.
"""

from __future__ import annotations

import argparse
import json
import logging
import math
import sys
from collections import defaultdict
from dataclasses import dataclass, field
from pathlib import Path

import cv2

from scripts.yolo_dataset import (
    Box,
    default_classes,
    discover,
    iou,
    load_manifest,
    read_labels,
    tile_id_for,
)

log = logging.getLogger("ceraflaw.evaluate_per_tile")

TARGET_MAP50 = 0.80
TARGET_TILE_RECALL = 0.95
PRODUCTION_FRAME = (1024, 768)
SWEEP = [round(0.05 * i, 2) for i in range(1, 20)]


def emit(text: str = "") -> None:
    sys.stdout.write(text + "\n")


@dataclass
class ImageResult:
    image: str
    tile: str
    truth: list[Box]
    preds: list[Box]


def wilson_interval(successes: int, total: int, z: float = 1.96) -> tuple[float, float]:
    """95% Wilson score interval for a proportion. Honest for small test sets."""
    if total == 0:
        return (0.0, 0.0)
    p = successes / total
    denom = 1 + z * z / total
    centre = (p + z * z / (2 * total)) / denom
    half = z * math.sqrt(p * (1 - p) / total + z * z / (4 * total * total)) / denom
    return (max(0.0, centre - half), min(1.0, centre + half))


def match_image(
    truth: list[Box], preds: list[Box], cls: int, iou_thr: float
) -> tuple[list[tuple[float, bool]], int]:
    """Greedy match by confidence for one class. Returns [(conf, is_tp)] and the GT count."""
    gts = [b for b in truth if b.cls == cls]
    used = [False] * len(gts)
    scored = []
    for p in sorted((b for b in preds if b.cls == cls), key=lambda b: -b.conf):
        best, best_iou = -1, iou_thr
        for i, g in enumerate(gts):
            if not used[i]:
                overlap = iou(p, g)
                if overlap >= best_iou:
                    best, best_iou = i, overlap
        if best >= 0:
            used[best] = True
        scored.append((p.conf, best >= 0))
    return scored, len(gts)


def average_precision(scored: list[tuple[float, bool]], n_gt: int) -> float:
    """All-point interpolated area under the precision-recall curve."""
    if n_gt == 0:
        return float("nan")
    scored = sorted(scored, key=lambda s: -s[0])
    tp = fp = 0
    recalls, precisions = [0.0], [1.0]
    for _, hit in scored:
        tp += hit
        fp += not hit
        recalls.append(tp / n_gt)
        precisions.append(tp / (tp + fp))
    for i in range(len(precisions) - 2, -1, -1):
        precisions[i] = max(precisions[i], precisions[i + 1])
    return sum((recalls[i] - recalls[i - 1]) * precisions[i] for i in range(1, len(recalls)))


@dataclass
class TileStats:
    threshold: float
    defect_tiles: int
    caught: int
    clean_tiles: int
    false_rejects: int
    per_class: dict[str, tuple[int, int]]  # class -> (tiles with class, caught with that class)
    missed: list[str] = field(default_factory=list)

    @property
    def recall(self) -> float:
        return self.caught / self.defect_tiles if self.defect_tiles else float("nan")

    @property
    def false_reject_rate(self) -> float:
        return self.false_rejects / self.clean_tiles if self.clean_tiles else float("nan")


def tile_stats(results: list[ImageResult], classes: list[str], threshold: float) -> TileStats:
    truth: dict[str, set[int]] = defaultdict(set)
    flagged: dict[str, set[int]] = defaultdict(set)
    for r in results:
        truth[r.tile].update(b.cls for b in r.truth)
        flagged[r.tile].update(b.cls for b in r.preds if b.conf >= threshold)
    defect = [t for t in truth if truth[t]]
    clean = [t for t in truth if not truth[t]]
    caught = [t for t in defect if flagged[t]]
    per_class = {}
    for idx, name in enumerate(classes):
        with_cls = [t for t in defect if idx in truth[t]]
        per_class[name] = (len(with_cls), sum(1 for t in with_cls if idx in flagged[t]))
    return TileStats(
        threshold=threshold,
        defect_tiles=len(defect),
        caught=len(caught),
        clean_tiles=len(clean),
        false_rejects=sum(1 for t in clean if flagged[t]),
        per_class=per_class,
        missed=sorted(set(defect) - set(caught)),
    )


@dataclass
class Evaluation:
    classes: list[str]
    images: int
    tiles: int
    conf: float
    per_class_box: dict[str, dict[str, float]]
    map50: float
    at_conf: TileStats
    sweep: list[TileStats]
    recommended_threshold: float | None
    target_map50: float
    target_tile_recall: float

    @property
    def failures(self) -> list[str]:
        out = []
        if not self.map50 >= self.target_map50:
            out.append(f"mAP50 {self.map50:.3f} < {self.target_map50}")
        if not self.at_conf.recall >= self.target_tile_recall:
            out.append(
                f"tile recall {self.at_conf.recall:.3f} < {self.target_tile_recall} at conf {self.conf}"
            )
        for name, (total, hit) in self.at_conf.per_class.items():
            if total and hit / total < self.target_tile_recall:
                out.append(f"{name} tile recall {hit / total:.3f} < {self.target_tile_recall}")
        return out

    def to_dict(self) -> dict:
        def tiles(s: TileStats) -> dict:
            lo, hi = wilson_interval(s.caught, s.defect_tiles)
            return {
                "threshold": s.threshold,
                "defect_tiles": s.defect_tiles,
                "caught": s.caught,
                "tile_recall": s.recall,
                "tile_recall_ci95": [lo, hi],
                "clean_tiles": s.clean_tiles,
                "false_rejects": s.false_rejects,
                "false_reject_rate": s.false_reject_rate,
                "per_class_tile_recall": {
                    k: {"tiles": t, "caught": h, "recall": h / t if t else None}
                    for k, (t, h) in s.per_class.items()
                },
                "missed_tiles": s.missed,
            }

        return {
            "classes": self.classes,
            "images": self.images,
            "tiles": self.tiles,
            "map50": self.map50,
            "per_class_box": self.per_class_box,
            "at_conf": tiles(self.at_conf),
            "sweep": [
                {
                    "threshold": s.threshold,
                    "tile_recall": s.recall,
                    "false_reject_rate": s.false_reject_rate,
                }
                for s in self.sweep
            ],
            "recommended_threshold": self.recommended_threshold,
            "targets": {"map50": self.target_map50, "tile_recall": self.target_tile_recall},
            "failures": self.failures,
            "passed": not self.failures,
        }


def evaluate(
    results: list[ImageResult],
    classes: list[str],
    conf: float = 0.25,
    iou_thr: float = 0.5,
    target_map50: float = TARGET_MAP50,
    target_tile_recall: float = TARGET_TILE_RECALL,
) -> Evaluation:
    per_class_box: dict[str, dict[str, float]] = {}
    aps = []
    for idx, name in enumerate(classes):
        scored: list[tuple[float, bool]] = []
        n_gt = 0
        for r in results:
            s, n = match_image(r.truth, r.preds, idx, iou_thr)
            scored.extend(s)
            n_gt += n
        ap = average_precision(scored, n_gt)
        kept = [hit for c, hit in scored if c >= conf]
        tp = sum(kept)
        per_class_box[name] = {
            "instances": n_gt,
            "ap50": ap,
            "precision": tp / len(kept) if kept else float("nan"),
            "recall": tp / n_gt if n_gt else float("nan"),
        }
        if n_gt:
            aps.append(ap)
    sweep = [tile_stats(results, classes, t) for t in SWEEP]
    good = [s.threshold for s in sweep if s.defect_tiles and s.recall >= target_tile_recall]
    return Evaluation(
        classes=classes,
        images=len(results),
        tiles=len({r.tile for r in results}),
        conf=conf,
        per_class_box=per_class_box,
        map50=sum(aps) / len(aps) if aps else float("nan"),
        at_conf=tile_stats(results, classes, conf),
        sweep=sweep,
        recommended_threshold=max(good) if good else None,
        target_map50=target_map50,
        target_tile_recall=target_tile_recall,
    )


def parse_size(text: str | None) -> tuple[int, int] | None:
    """``"1024x768"`` -> (1024, 768); ``"none"`` or empty -> None (keep the native size)."""
    if not text or text.lower() == "none":
        return None
    try:
        w, h = (int(v) for v in text.lower().split("x"))
    except ValueError as exc:
        raise argparse.ArgumentTypeError(
            f"size must look like 1024x768 or none, not {text!r}"
        ) from exc
    if w <= 0 or h <= 0:
        raise argparse.ArgumentTypeError(f"size must be positive, not {text!r}")
    return (w, h)


def prepare_frame(frame, frame_size: tuple[int, int] | None):
    """Resize like the station does before inference (None keeps the native size, as phones do)."""
    return frame if frame_size is None else cv2.resize(frame, frame_size)


def model_predictions(
    model_path: Path,
    images: list[Path],
    frame_size: tuple[int, int] | None = PRODUCTION_FRAME,
    imgsz: int | None = None,
) -> dict[Path, list[Box]]:
    """Run the model on each image.

    ``frame_size`` is the resize applied before inference (the station uses 1024x768) and
    ``imgsz`` the size YOLO letterboxes to (None = the size the model was trained at). Compare a
    640 and a 1024 model with ``--imgsz 640`` / ``--imgsz 1024`` and, for a higher-resolution
    station feed, a larger ``--frame-size``.
    """
    from ultralytics import YOLO  # lazy: heavy, and not needed in tests

    model = YOLO(str(model_path))
    kwargs = {"conf": 0.001, "verbose": False}
    if imgsz:
        kwargs["imgsz"] = imgsz
    out = {}
    for path in images:
        frame = cv2.imread(str(path))
        if frame is None:
            log.warning("skipping unreadable %s", path)
            continue
        frame = prepare_frame(frame, frame_size)
        h, w = frame.shape[:2]
        rows = model.predict(frame, **kwargs)[0].boxes.data.cpu().tolist()
        out[path] = [
            Box.from_xyxy(int(c), x1 / w, y1 / h, x2 / w, y2 / h, float(sc))
            for x1, y1, x2, y2, sc, c in rows
        ]
    return out


def saved_predictions(
    pred_dir: Path, images: list[Path], num_classes: int
) -> dict[Path, list[Box]]:
    """Read ``yolo predict save_txt=True save_conf=True`` output; a missing file means no boxes."""
    return {p: read_labels(pred_dir / f"{p.stem}.txt", num_classes, with_conf=True) for p in images}


def fmt(v: float | None) -> str:
    return "n/a" if v is None or (isinstance(v, float) and math.isnan(v)) else f"{v:.3f}"


def print_evaluation(ev: Evaluation) -> None:
    s = ev.at_conf
    lo, hi = wilson_interval(s.caught, s.defect_tiles)
    emit(f"# Per-tile evaluation ({ev.images} images, {ev.tiles} tiles, conf {ev.conf})\n")
    emit("| Class | Instances | AP50 | Precision | Recall | Tiles | Tile recall |")
    emit("|---|---:|---:|---:|---:|---:|---:|")
    for name, m in ev.per_class_box.items():
        tiles, hit = s.per_class[name]
        emit(
            f"| `{name}` | {m['instances']} | {fmt(m['ap50'])} | {fmt(m['precision'])} | "
            f"{fmt(m['recall'])} | {tiles} | {fmt(hit / tiles if tiles else None)} |"
        )
    emit(f"\n- mAP50: **{fmt(ev.map50)}** (target {ev.target_map50})")
    emit(
        f"- Tile recall: **{fmt(s.recall)}** ({s.caught}/{s.defect_tiles}, 95% CI {lo:.3f}-{hi:.3f}; "
        f"target {ev.target_tile_recall})"
    )
    emit(
        f"- False reject rate on clean tiles: {fmt(s.false_reject_rate)} ({s.false_rejects}/{s.clean_tiles})"
    )
    rec = ev.recommended_threshold
    emit(
        f"- Highest threshold keeping tile recall >= {ev.target_tile_recall}: "
        + (
            f"{rec} (set CERAFLAW_CONFIDENCE)"
            if rec is not None
            else "none: the model misses too many tiles"
        )
    )
    if s.missed:
        shown = ", ".join(s.missed[:20])
        emit(f"- Missed tiles ({len(s.missed)}): {shown}{' ...' if len(s.missed) > 20 else ''}")
    emit("\n| Threshold | Tile recall | False reject rate |")
    emit("|---:|---:|---:|")
    for t in ev.sweep:
        emit(f"| {t.threshold:.2f} | {fmt(t.recall)} | {fmt(t.false_reject_rate)} |")
    emit(
        "\nPASS: all targets met."
        if not ev.failures
        else "\nBELOW TARGET:\n- " + "\n- ".join(ev.failures)
    )


def _finite(value):
    """Replace NaN with None so the JSON is valid."""
    if isinstance(value, float) and math.isnan(value):
        return None
    if isinstance(value, dict):
        return {k: _finite(v) for k, v in value.items()}
    if isinstance(value, list | tuple):
        return [_finite(v) for v in value]
    return value


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Per-tile evaluation of a CeraFlaw model")
    parser.add_argument("dataset_dir", type=Path)
    parser.add_argument("--split", default="test", help="split to score (test, val, train or all)")
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument("--model", type=Path, help="YOLO weights to run")
    source.add_argument(
        "--predictions", type=Path, help="folder of saved YOLO txt predictions with conf"
    )
    parser.add_argument("--manifest", type=Path, help="CSV with image and tile_id columns")
    parser.add_argument(
        "--group-regex",
        help=r"regex on the file stem with a 'tile' group, e.g. '^(?P<tile>.+)_v\d+$'",
    )
    parser.add_argument(
        "--conf", type=float, default=0.25, help="operating threshold (CERAFLAW_CONFIDENCE)"
    )
    parser.add_argument("--iou", type=float, default=0.5)
    parser.add_argument(
        "--frame-size",
        type=parse_size,
        default=PRODUCTION_FRAME,
        help="resize before inference, WxH or none (default 1024x768, as the station does)",
    )
    parser.add_argument(
        "--no-resize", action="store_true", help="same as --frame-size none (phones)"
    )
    parser.add_argument(
        "--imgsz",
        type=int,
        help="YOLO inference size, e.g. 640 or 1024 (default: the model's training size)",
    )
    parser.add_argument("--target-map50", type=float, default=TARGET_MAP50)
    parser.add_argument("--target-tile-recall", type=float, default=TARGET_TILE_RECALL)
    parser.add_argument("--json", type=Path, help="write the full results here")
    parser.add_argument("--fail-under", action="store_true", help="exit 1 when a target is missed")
    args = parser.parse_args(argv)
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")

    classes = default_classes()
    samples = discover(args.dataset_dir, None if args.split == "all" else args.split)
    if not samples:
        parser.error(f"no images for split '{args.split}' under {args.dataset_dir}")
    unlabelled = [s.image.name for s in samples if s.label is None]
    if unlabelled:
        log.warning("%d images have no label file and are scored as clean tiles", len(unlabelled))
    images = [s.image for s in samples]
    if args.model:
        frame_size = None if args.no_resize else args.frame_size
        preds = model_predictions(args.model, images, frame_size, args.imgsz)
    else:
        preds = saved_predictions(args.predictions, images, len(classes))

    manifest = load_manifest(args.manifest)
    results = [
        ImageResult(
            image=s.image.name,
            tile=tile_id_for(s.image, args.dataset_dir, manifest, args.group_regex),
            truth=read_labels(s.label, len(classes)),
            preds=preds[s.image],
        )
        for s in samples
        if s.image in preds
    ]
    ev = evaluate(results, classes, args.conf, args.iou, args.target_map50, args.target_tile_recall)
    print_evaluation(ev)
    if args.json:
        args.json.write_text(json.dumps(_finite(ev.to_dict()), indent=2), encoding="utf-8")
    return 1 if args.fail_under and ev.failures else 0


if __name__ == "__main__":
    sys.exit(main())
