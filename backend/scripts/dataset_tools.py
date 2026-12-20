"""Dataset validation, class-balance checks and synthetic augmentation for CeraFlaw.

Usage (from ``backend/``):
    PYTHONPATH=. python scripts/dataset_tools.py validate DATASET [--manifest m.csv] [--json out.json]
    PYTHONPATH=. python scripts/dataset_tools.py balance DATASET [--manifest m.csv] [--strict]
    PYTHONPATH=. python scripts/dataset_tools.py audit DATASET          # alias of balance
    PYTHONPATH=. python scripts/dataset_tools.py splits DATASET [--manifest m.csv] \
        [--augment-manifest aug/augment_manifest.csv] [--freeze test.sha256 | --frozen test.sha256]
    PYTHONPATH=. python scripts/dataset_tools.py augment IMAGES LABELS OUT \
        [--ops glare,blur,rotate,flip,brightness,copypaste] [--copies 1] [--seed 0] \
        [--balance --max-copies 4]

``validate``, ``splits`` and ``balance --strict`` exit with status 1 when they find a blocking problem,
so they can gate a training run in CI. See docs/ml/dataset-plan.md for the targets.
"""

from __future__ import annotations

import argparse
import csv
import hashlib
import json
import logging
import math
import random
import re
import sys
from collections import Counter, defaultdict
from dataclasses import asdict, dataclass, field
from pathlib import Path

import cv2
import numpy as np

from scripts.yolo_dataset import (
    Box,
    default_classes,
    dhash,
    discover,
    iou,
    is_image,
    load_manifest,
    manifest_row,
    parse_label_text,
    read_labels,
    tile_id_for,
    write_labels,
)

log = logging.getLogger("ceraflaw.dataset_tools")

# Targets from docs/ml/dataset-plan.md.
MIN_TRAIN_INSTANCES = 1500
MIN_TEST_DEFECT_TILES = 150
MIN_NEGATIVE_RATIO = 0.20
MAX_IMBALANCE = 3.0
# COCO size buckets, expressed as a share of a 640x640 image.
SMALL_AREA = (32 / 640) ** 2
MEDIUM_AREA = (96 / 640) ** 2


def emit(text: str = "") -> None:
    sys.stdout.write(text + "\n")


# --------------------------------------------------------------------------- validate


@dataclass
class Issue:
    level: str  # "error" blocks training, "warning" needs a look
    code: str
    path: str
    detail: str


@dataclass
class ValidationReport:
    images: int = 0
    labelled: int = 0
    negatives: int = 0
    boxes: int = 0
    issues: list[Issue] = field(default_factory=list)

    @property
    def errors(self) -> list[Issue]:
        return [i for i in self.issues if i.level == "error"]

    @property
    def warnings(self) -> list[Issue]:
        return [i for i in self.issues if i.level == "warning"]

    def add(self, level: str, code: str, path: Path | str, detail: str) -> None:
        self.issues.append(Issue(level, code, str(path), detail))


def _near_duplicate_pairs(hashes: list[tuple[int, int]], max_distance: int) -> set[tuple[int, int]]:
    """Index pairs whose hashes are within ``max_distance`` bits.

    Splits the 64-bit hash into ``max_distance + 1`` bands: two hashes that close must share at
    least one band exactly (pigeonhole), so only same-band candidates are compared.
    """
    bands = max_distance + 1
    width = 64 // bands
    buckets: dict[tuple[int, int], list[int]] = defaultdict(list)
    for idx, (_, h) in enumerate(hashes):
        for band in range(bands):
            buckets[(band, (h >> (band * width)) & ((1 << width) - 1))].append(idx)
    pairs: set[tuple[int, int]] = set()
    for members in buckets.values():
        for i, a in enumerate(members):
            for b in members[i + 1 :]:
                if (hashes[a][1] ^ hashes[b][1]).bit_count() <= max_distance:
                    pairs.add((min(a, b), max(a, b)))
    return pairs


def validate_dataset(
    root: Path,
    classes: list[str],
    manifest_path: Path | None = None,
    group_regex: str | None = None,
    min_box_px: int = 4,
    near_dup_bits: int = 4,
) -> ValidationReport:
    report = ValidationReport()
    manifest = load_manifest(manifest_path)
    samples = discover(root)
    report.images = len(samples)
    used_labels: set[Path] = set()
    md5_seen: dict[str, list[int]] = defaultdict(list)
    hashes: list[tuple[int, int]] = []
    tile_splits: dict[str, set[str]] = defaultdict(set)

    for idx, sample in enumerate(samples):
        image = cv2.imread(str(sample.image))
        if image is None:
            report.add("error", "unreadable-image", sample.image, "OpenCV cannot decode it")
            continue
        height, width = image.shape[:2]
        md5_seen[hashlib.md5(sample.image.read_bytes()).hexdigest()].append(idx)
        hashes.append((idx, dhash(image)))
        tile_splits[tile_id_for(sample.image, root, manifest, group_regex)].add(sample.split)

        if sample.label is None:
            report.add(
                "error",
                "missing-label",
                sample.image,
                "no label file; clean tiles need an empty .txt",
            )
            continue
        used_labels.add(sample.label.resolve())
        report.labelled += 1
        boxes, problems = parse_label_text(sample.label.read_text(encoding="utf-8"), len(classes))
        for problem in problems:
            report.add("error", "bad-label", sample.label, problem)
        if not boxes and not problems:
            report.negatives += 1
        report.boxes += len(boxes)

        for box in boxes:
            x1, y1, x2, y2 = box.xyxy
            if x1 < -0.01 or y1 < -0.01 or x2 > 1.01 or y2 > 1.01:
                report.add(
                    "warning",
                    "box-outside-image",
                    sample.label,
                    f"{box.to_line()} spills past the edge",
                )
            if box.w * width < min_box_px or box.h * height < min_box_px:
                report.add(
                    "warning",
                    "tiny-box",
                    sample.label,
                    f"{classes[box.cls]} box is {box.w * width:.0f}x{box.h * height:.0f} px",
                )
        for i, a in enumerate(boxes):
            for b in boxes[i + 1 :]:
                if a.cls == b.cls and iou(a, b) >= 0.9:
                    report.add(
                        "warning",
                        "duplicate-box",
                        sample.label,
                        f"two {classes[a.cls]} boxes overlap IoU>=0.9",
                    )

    for label in sorted(root.rglob("*.txt")):
        if "labels" in label.relative_to(root).parts and label.resolve() not in used_labels:
            report.add("warning", "orphan-label", label, "label file has no image")

    for members in md5_seen.values():
        if len(members) < 2:
            continue
        splits = {samples[i].split for i in members}
        names = ", ".join(samples[i].image.name for i in members)
        if len(splits) > 1:
            report.add(
                "error",
                "leak-exact-duplicate",
                names,
                f"identical image in splits {sorted(splits)}",
            )
        else:
            report.add("warning", "exact-duplicate", names, "identical image repeated in one split")

    exact_pairs = {tuple(sorted(m[:2])) for m in md5_seen.values() if len(m) > 1}
    for a, b in sorted(_near_duplicate_pairs(hashes, near_dup_bits)):
        ia, ib = hashes[a][0], hashes[b][0]
        if (min(ia, ib), max(ia, ib)) in exact_pairs:
            continue
        if samples[ia].split != samples[ib].split:
            report.add(
                "warning",
                "leak-near-duplicate",
                f"{samples[ia].image.name}, {samples[ib].image.name}",
                f"look alike across {samples[ia].split}/{samples[ib].split}; same tile or frame?",
            )

    if manifest or group_regex:
        for tile, splits in sorted(tile_splits.items()):
            if len(splits) > 1:
                report.add("error", "leak-tile", tile, f"tile appears in splits {sorted(splits)}")
    return report


def print_validation(report: ValidationReport, limit: int = 50) -> None:
    emit(
        f"Images: {report.images}  labelled: {report.labelled}  clean tiles: {report.negatives}  boxes: {report.boxes}"
    )
    emit(f"Errors: {len(report.errors)}  warnings: {len(report.warnings)}")
    by_code = Counter((i.level, i.code) for i in report.issues)
    for (level, code), n in sorted(by_code.items()):
        emit(f"  {level:7} {code:22} {n}")
    for issue in report.issues[:limit]:
        emit(f"- [{issue.level}] {issue.code}: {issue.path}: {issue.detail}")
    if len(report.issues) > limit:
        emit(f"... {len(report.issues) - limit} more (use --json for the full list)")


# --------------------------------------------------------------------------- splits

# Plan section 5: about 70/15/15 by tile, stratified so each class keeps its share.
TARGET_SPLIT_RATIOS = {"train": 0.70, "val": 0.15, "test": 0.15}
SPLIT_TOLERANCE = 0.05
# Names augment_folder gives its outputs, used to spot augmented copies with no manifest.
AUGMENTED_NAME = re.compile(
    r"_(?:bal\d+_)?(?:glare|blur|rotate|flip|brightness|copypaste)\d*$", re.IGNORECASE
)


@dataclass
class SplitReport:
    tiles: dict[str, int]
    images: dict[str, int]
    # split -> class name (or "clean") -> share of that split's tiles showing it
    tile_share: dict[str, dict[str, float]]
    issues: list[Issue] = field(default_factory=list)

    @property
    def errors(self) -> list[Issue]:
        return [i for i in self.issues if i.level == "error"]

    @property
    def warnings(self) -> list[Issue]:
        return [i for i in self.issues if i.level == "warning"]

    def add(self, level: str, code: str, path: Path | str, detail: str) -> None:
        self.issues.append(Issue(level, code, str(path), detail))


def _file_sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


def split_checksums(root: Path, split: str = "test") -> dict[str, str]:
    """SHA-256 of every image and label in one split, keyed by path relative to ``root``."""
    out: dict[str, str] = {}
    for sample in discover(root, split):
        for path in (sample.image, sample.label):
            if path is not None:
                out[path.relative_to(root).as_posix()] = _file_sha256(path)
    return dict(sorted(out.items()))


def write_checksums(checksums: dict[str, str], path: Path) -> None:
    """Write ``sha256sum``-compatible lines, so ``sha256sum -c`` can check them too."""
    path.write_text("".join(f"{h}  {p}\n" for p, h in checksums.items()), encoding="utf-8")


def read_checksums(path: Path) -> dict[str, str]:
    out = {}
    for line in path.read_text(encoding="utf-8").splitlines():
        if line.strip():
            digest, rel = line.split(maxsplit=1)
            out[rel.strip().lstrip("*")] = digest
    return out


def verify_splits(
    root: Path,
    classes: list[str],
    manifest_path: Path | None = None,
    group_regex: str | None = None,
    ratios: dict[str, float] | None = None,
    tolerance: float = SPLIT_TOLERANCE,
    augment_manifest: Path | None = None,
    frozen: Path | None = None,
) -> SplitReport:
    """Check the train/val/test split itself, by tile, against plan section 5.

    Errors: a missing split, images outside any split folder, a tile in two splits, a class
    absent from a split, augmented copies (or their sources) in val/test, and a frozen test
    split that changed. Warnings: tile ratios off target and per-class shares that drift from
    train by more than ``tolerance`` (the split is not stratified).
    """
    ratios = ratios or TARGET_SPLIT_RATIOS
    manifest = load_manifest(manifest_path)
    grouped = bool(manifest or group_regex)
    samples = discover(root)
    tile_classes: dict[str, dict[str, set[int]]] = defaultdict(lambda: defaultdict(set))
    tile_splits: dict[str, set[str]] = defaultdict(set)
    images: Counter = Counter()
    unsplit = []
    for sample in samples:
        if sample.split == "all":
            unsplit.append(sample.image)
            continue
        tile = tile_id_for(sample.image, root, manifest, group_regex)
        tile_splits[tile].add(sample.split)
        tile_classes[sample.split][tile].update(
            b.cls for b in read_labels(sample.label, len(classes))
        )
        images[sample.split] += 1

    tiles = {split: len(tile_classes[split]) for split in ratios}
    share: dict[str, dict[str, float]] = {}
    for split in ratios:
        per_tile = tile_classes[split].values()
        n = len(per_tile) or 1
        share[split] = {
            name: sum(1 for c in per_tile if i in c) / n for i, name in enumerate(classes)
        }
        share[split]["clean"] = sum(1 for c in per_tile if not c) / n
    report = SplitReport(tiles, dict(images), share)

    if unsplit:
        report.add(
            "error",
            "no-split",
            unsplit[0].parent,
            f"{len(unsplit)} images are not under a train/val/test folder",
        )
    for split in ratios:
        if not tiles[split]:
            report.add("error", "missing-split", split, f"no images in the {split} split")
    for tile, splits in sorted(tile_splits.items()):
        if len(splits) > 1:
            if grouped:
                report.add("error", "leak-tile", tile, f"tile appears in splits {sorted(splits)}")
            else:
                report.add(
                    "warning",
                    "same-stem-across-splits",
                    tile,
                    f"file name in {sorted(splits)}; pass --manifest or --group-regex to check tiles",
                )

    total = sum(tiles.values())
    if total:
        for split, target in ratios.items():
            actual = tiles[split] / total
            if abs(actual - target) > tolerance:
                report.add(
                    "warning",
                    "split-ratio",
                    split,
                    f"{actual:.0%} of tiles (target {target:.0%} +/- {tolerance:.0%})",
                )
    for split in ratios:
        if not tiles[split]:
            continue
        for idx, name in enumerate(classes):
            if not any(idx in c for c in tile_classes[split].values()):
                report.add("error", "class-missing", split, f"no tile with {name}")
    if tiles.get("train"):
        for split in ratios:
            if split == "train" or not tiles[split]:
                continue
            for name, value in share[split].items():
                drift = value - share["train"][name]
                if abs(drift) > tolerance:
                    report.add(
                        "warning",
                        "not-stratified",
                        split,
                        f"{name} on {value:.0%} of tiles vs {share['train'][name]:.0%} in train",
                    )

    eval_images = {s.image.name: s.split for s in samples if s.split in {"val", "test"}}
    train_names = {s.image.name for s in samples if s.split == "train"}
    if augment_manifest is not None:
        with augment_manifest.open(newline="", encoding="utf-8") as fh:
            rows = list(csv.DictReader(fh))
        for row in rows:
            if row.get("image") in eval_images:
                report.add(
                    "error",
                    "augmented-in-eval",
                    row["image"],
                    f"augmented copy is in {eval_images[row['image']]}; augment train only",
                )
            source = row.get("source")
            if source in eval_images and source in train_names:
                report.add(
                    "warning",
                    "ambiguous-source",
                    row["image"],
                    f"source name {source} exists in train and {eval_images[source]}; rename one",
                )
            elif source in eval_images:
                report.add(
                    "error",
                    "augment-source-leak",
                    row["image"],
                    f"made from {row['source']}, which is in {eval_images[row['source']]}",
                )
    else:
        for name, split in sorted(eval_images.items()):
            if AUGMENTED_NAME.search(Path(name).stem):
                report.add(
                    "warning",
                    "looks-augmented",
                    name,
                    f"name looks like an augment output but it is in {split}",
                )

    if frozen is not None:
        expected = read_checksums(frozen)
        actual = split_checksums(root, "test")
        for rel in sorted(set(expected) | set(actual)):
            if rel not in actual:
                report.add("error", "frozen-test-changed", rel, "missing from the test split")
            elif rel not in expected:
                report.add("error", "frozen-test-changed", rel, "added to the frozen test split")
            elif expected[rel] != actual[rel]:
                report.add("error", "frozen-test-changed", rel, "content changed since freezing")
    return report


def print_splits(report: SplitReport, limit: int = 50) -> None:
    total = sum(report.tiles.values()) or 1
    emit(
        "| Split | Tiles | Share | Images | "
        + " | ".join(next(iter(report.tile_share.values())))
        + " |"
    )
    emit("|---|---:|---:|---:|" + "---:|" * len(next(iter(report.tile_share.values()))))
    for split, n in report.tiles.items():
        shares = " | ".join(f"{v:.0%}" for v in report.tile_share[split].values())
        emit(f"| {split} | {n} | {n / total:.0%} | {report.images.get(split, 0)} | {shares} |")
    emit(f"\nErrors: {len(report.errors)}  warnings: {len(report.warnings)}")
    for issue in report.issues[:limit]:
        emit(f"- [{issue.level}] {issue.code}: {issue.path}: {issue.detail}")
    if len(report.issues) > limit:
        emit(f"... {len(report.issues) - limit} more")


# --------------------------------------------------------------------------- balance


@dataclass
class SplitStats:
    images: int = 0
    negatives: int = 0
    instances: Counter = field(default_factory=Counter)
    images_with_class: Counter = field(default_factory=Counter)
    size_buckets: dict[int, Counter] = field(default_factory=lambda: defaultdict(Counter))
    tiles: set = field(default_factory=set)
    defect_tiles: set = field(default_factory=set)
    attributes: dict[str, Counter] = field(default_factory=lambda: defaultdict(Counter))

    @property
    def negative_ratio(self) -> float:
        return self.negatives / self.images if self.images else 0.0


@dataclass
class BalanceReport:
    classes: list[str]
    splits: dict[str, SplitStats]
    failures: list[str]
    # Non-blocking: imbalance in every split and size skew, with what to do about it.
    warnings: list[str] = field(default_factory=list)

    def oversample_factors(self, split: str = "train") -> dict[str, float | None]:
        stats = self.splits.get(split) or next(iter(self.splits.values()), SplitStats())
        counts = [stats.images_with_class[i] for i in range(len(self.classes))]
        top = max(counts, default=0)
        return {
            name: round(top / c, 2) if c else None
            for name, c in zip(self.classes, counts, strict=True)
        }


def balance_dataset(
    root: Path,
    classes: list[str],
    manifest_path: Path | None = None,
    group_regex: str | None = None,
    min_train_instances: int = MIN_TRAIN_INSTANCES,
    min_test_defect_tiles: int = MIN_TEST_DEFECT_TILES,
    min_negative_ratio: float = MIN_NEGATIVE_RATIO,
    max_imbalance: float = MAX_IMBALANCE,
) -> BalanceReport:
    manifest = load_manifest(manifest_path)
    splits: dict[str, SplitStats] = defaultdict(SplitStats)
    for sample in discover(root):
        stats = splits[sample.split]
        stats.images += 1
        boxes = read_labels(sample.label, len(classes))
        tile = tile_id_for(sample.image, root, manifest, group_regex)
        stats.tiles.add(tile)
        if sample.label is not None and not boxes:
            stats.negatives += 1
        if boxes:
            stats.defect_tiles.add(tile)
        for cls in {b.cls for b in boxes}:
            stats.images_with_class[cls] += 1
        for box in boxes:
            stats.instances[box.cls] += 1
            bucket = (
                "small"
                if box.area < SMALL_AREA
                else "medium"
                if box.area < MEDIUM_AREA
                else "large"
            )
            stats.size_buckets[box.cls][bucket] += 1
        for key, value in manifest_row(manifest, sample.image, root).items():
            if key not in {"image", "tile_id"} and value:
                stats.attributes[key][value.strip()] += 1

    failures: list[str] = []
    train = splits.get("train") or splits.get("all")
    if train is not None:
        for idx, name in enumerate(classes):
            if train.instances[idx] < min_train_instances:
                failures.append(
                    f"train: {name} has {train.instances[idx]} instances (< {min_train_instances})"
                )
        present = [train.instances[i] for i in range(len(classes))]
        if min(present, default=0) > 0 and max(present) / min(present) > max_imbalance:
            failures.append(
                f"train: class imbalance {max(present) / min(present):.1f}x (> {max_imbalance}x)"
            )
    for name, stats in splits.items():
        if stats.images and stats.negative_ratio < min_negative_ratio:
            failures.append(
                f"{name}: clean tiles are {stats.negative_ratio:.0%} of images (< {min_negative_ratio:.0%})"
            )
    test = splits.get("test")
    if test is None:
        failures.append("no test split: freeze one before training (docs/ml/dataset-plan.md)")
    elif len(test.defect_tiles) < min_test_defect_tiles:
        failures.append(
            f"test: {len(test.defect_tiles)} defective tiles (< {min_test_defect_tiles})"
        )
    return BalanceReport(
        classes, dict(splits), failures, imbalance_warnings(classes, splits, max_imbalance)
    )


def imbalance_warnings(
    classes: list[str],
    splits: dict[str, SplitStats],
    max_imbalance: float = MAX_IMBALANCE,
    max_small_share: float = 0.5,
) -> list[str]:
    """Class-imbalance warnings for every split, each with a suggested fix.

    ``balance_dataset`` only *fails* on train imbalance; a skewed val or test split also hides
    a weak class in the averaged mAP50, so it is warned about here. Also flags classes whose
    boxes are mostly small (< 32 px at 640), which 640 px training resolves poorly.
    """
    out: list[str] = []
    for split, stats in sorted(splits.items()):
        counts = {name: stats.instances[i] for i, name in enumerate(classes)}
        if not any(counts.values()):
            continue
        top_name = max(counts, key=counts.get)
        top = counts[top_name]
        for name, n in counts.items():
            if n == 0:
                out.append(f"{split}: no {name} instances; that class scores AP 0 here")
            elif top / n > max_imbalance:
                hint = (
                    f"augment --balance (repeat factor ~x{math.ceil(top / n)})"
                    if split in {"train", "all"}
                    else "collect more tiles with it; never augment val/test"
                )
                out.append(
                    f"{split}: {name} has {n} instances, {top / n:.1f}x fewer than "
                    f"{top_name} ({top}); {hint}"
                )
    train = splits.get("train") or splits.get("all")
    if train is not None:
        for idx, name in enumerate(classes):
            sizes = train.size_buckets[idx]
            total = sum(sizes.values())
            if total and sizes["small"] / total > max_small_share:
                out.append(
                    f"train: {sizes['small'] / total:.0%} of {name} boxes are small "
                    "(< 32 px at 640); train at imgsz 1024 or on tiled crops"
                )
    return out


def print_balance(report: BalanceReport) -> None:
    for split, stats in sorted(report.splits.items()):
        emit(
            f"\n## {split}: {stats.images} images, {len(stats.tiles)} tiles, "
            f"{stats.negatives} clean ({stats.negative_ratio:.0%})"
        )
        emit("| Class | Instances | Images | Small | Medium | Large |")
        emit("|---|---:|---:|---:|---:|---:|")
        for idx, name in enumerate(report.classes):
            sizes = stats.size_buckets[idx]
            emit(
                f"| `{name}` | {stats.instances[idx]} | {stats.images_with_class[idx]} | "
                f"{sizes['small']} | {sizes['medium']} | {sizes['large']} |"
            )
        for attr, counts in sorted(stats.attributes.items()):
            emit(f"- {attr}: " + ", ".join(f"{v} {n}" for v, n in counts.most_common()))
    emit(
        "\nOversample factors for train (images per class vs the largest class): "
        + ", ".join(
            f"{k} x{v}" if v else f"{k} (no data)" for k, v in report.oversample_factors().items()
        )
    )
    if report.warnings:
        emit("\nImbalance warnings:")
        for warning in report.warnings:
            emit(f"- {warning}")
    if report.failures:
        emit("\nBelow target:")
        for failure in report.failures:
            emit(f"- {failure}")
    else:
        emit("\nAll balance targets met.")


# --------------------------------------------------------------------------- augment

DEFAULT_OPS = ("glare", "blur", "rotate", "flip", "brightness", "copypaste")
# Edge chips only make sense on the tile edge, so copy-paste uses the other classes by default.
DEFAULT_PASTE_CLASSES = ("surface-defect", "line/crack")


def aug_glare(img: np.ndarray, rng: random.Random) -> np.ndarray:
    """Add 1-3 soft specular highlights, like light bars reflecting off glossy glaze."""
    h, w = img.shape[:2]
    mask = np.zeros((h, w), np.float32)
    for _ in range(rng.randint(1, 3)):
        centre = (rng.randint(0, w - 1), rng.randint(0, h - 1))
        axes = (rng.randint(w // 20 + 1, w // 4 + 2), rng.randint(h // 40 + 1, h // 8 + 2))
        cv2.ellipse(mask, centre, axes, rng.uniform(0, 180), 0, 360, rng.uniform(0.45, 0.85), -1)
    sigma = max(h, w) / 30
    mask = cv2.GaussianBlur(mask, (0, 0), sigma)[..., None]
    out = img.astype(np.float32) * (1 - mask) + 255.0 * mask
    return np.clip(out, 0, 255).astype(np.uint8)


def aug_blur(img: np.ndarray, rng: random.Random) -> np.ndarray:
    """Gaussian, motion (along the conveyor) or defocus blur."""
    kind = rng.choice(("gaussian", "motion", "defocus"))
    if kind == "gaussian":
        k = rng.choice((3, 5, 7))
        return cv2.GaussianBlur(img, (k, k), 0)
    if kind == "motion":
        length = rng.randint(5, 15)
        kernel = np.zeros((length, length), np.float32)
        kernel[length // 2, :] = 1.0 / length
        return cv2.filter2D(img, -1, kernel)
    radius = rng.randint(2, 4)
    kernel = np.zeros((2 * radius + 1, 2 * radius + 1), np.float32)
    cv2.circle(kernel, (radius, radius), radius, 1.0, -1)
    return cv2.filter2D(img, -1, kernel / kernel.sum())


def aug_brightness(img: np.ndarray, rng: random.Random) -> np.ndarray:
    return cv2.convertScaleAbs(img, alpha=rng.uniform(0.75, 1.25), beta=rng.uniform(-25, 25))


def flip_boxes(boxes: list[Box], horizontal: bool) -> list[Box]:
    if horizontal:
        return [Box(b.cls, 1 - b.cx, b.cy, b.w, b.h) for b in boxes]
    return [Box(b.cls, b.cx, 1 - b.cy, b.w, b.h) for b in boxes]


def aug_flip(img: np.ndarray, boxes: list[Box], rng: random.Random) -> tuple[np.ndarray, list[Box]]:
    horizontal = rng.random() < 0.5
    return cv2.flip(img, 1 if horizontal else 0), flip_boxes(boxes, horizontal)


def rotate90(img: np.ndarray, boxes: list[Box], quarter_turns: int) -> tuple[np.ndarray, list[Box]]:
    """Rotate clockwise by 90-degree steps. Boxes stay exact."""
    quarter_turns %= 4
    for _ in range(quarter_turns):
        img = cv2.rotate(img, cv2.ROTATE_90_CLOCKWISE)
        boxes = [Box(b.cls, 1 - b.cy, b.cx, b.h, b.w) for b in boxes]
    return img, boxes


def rotate_small(
    img: np.ndarray, boxes: list[Box], angle: float, min_visible: float = 0.4
) -> tuple[np.ndarray, list[Box]]:
    """Rotate by ``angle`` degrees around the centre, keeping the frame size.

    Boxes become the enclosing box of the rotated corners, clipped to the frame; boxes with
    less than ``min_visible`` of their area left in frame are dropped. Borders are filled with
    black (not reflected), so no unlabelled copy of a defect is created.
    """
    h, w = img.shape[:2]
    matrix = cv2.getRotationMatrix2D((w / 2, h / 2), angle, 1.0)
    out = cv2.warpAffine(
        img, matrix, (w, h), flags=cv2.INTER_LINEAR, borderMode=cv2.BORDER_CONSTANT
    )
    new_boxes = []
    for b in boxes:
        x1, y1, x2, y2 = b.xyxy
        corners = np.array([[x1 * w, y1 * h], [x2 * w, y1 * h], [x2 * w, y2 * h], [x1 * w, y2 * h]])
        rotated = np.hstack([corners, np.ones((4, 1))]) @ matrix.T
        rx1, ry1 = rotated.min(axis=0)
        rx2, ry2 = rotated.max(axis=0)
        cx1, cy1, cx2, cy2 = max(rx1, 0), max(ry1, 0), min(rx2, w), min(ry2, h)
        if cx2 <= cx1 or cy2 <= cy1:
            continue
        if (cx2 - cx1) * (cy2 - cy1) < min_visible * (rx2 - rx1) * (ry2 - ry1):
            continue
        new_boxes.append(Box.from_xyxy(b.cls, cx1 / w, cy1 / h, cx2 / w, cy2 / h))
    return out, new_boxes


def aug_rotate(
    img: np.ndarray, boxes: list[Box], rng: random.Random, max_angle: float = 10.0
) -> tuple[np.ndarray, list[Box]]:
    if rng.random() < 0.5:
        return rotate90(img, boxes, rng.randint(1, 3))
    return rotate_small(img, boxes, rng.uniform(-max_angle, max_angle))


@dataclass
class DefectPatch:
    cls: int
    pixels: np.ndarray
    source: str
    # Where the labelled defect sits inside the padded crop, as fractions (x1, y1, x2, y2).
    inner: tuple[float, float, float, float] = (0.0, 0.0, 1.0, 1.0)


def collect_patches(
    images_dir: Path, labels_dir: Path, class_ids: set[int], num_classes: int, pad: float = 0.15
) -> list[DefectPatch]:
    """Cut every labelled defect of the given classes (plus a margin) out of a folder."""
    patches = []
    for img_path in sorted(p for p in images_dir.iterdir() if is_image(p)):
        boxes = [
            b
            for b in read_labels(labels_dir / f"{img_path.stem}.txt", num_classes)
            if b.cls in class_ids
        ]
        if not boxes:
            continue
        img = cv2.imread(str(img_path))
        if img is None:
            continue
        h, w = img.shape[:2]
        for b in boxes:
            x1, y1, x2, y2 = b.xyxy
            # Margin of pad x box size but at least 8 px, so thin cracks don't touch the crop edge.
            px, py = max(b.w * pad, 8 / w), max(b.h * pad, 8 / h)
            ix1, iy1 = int(max(0, (x1 - px) * w)), int(max(0, (y1 - py) * h))
            ix2, iy2 = int(min(w, (x2 + px) * w)), int(min(h, (y2 + py) * h))
            if ix2 - ix1 >= 4 and iy2 - iy1 >= 4:
                cw, ch = ix2 - ix1, iy2 - iy1
                inner = (
                    (x1 * w - ix1) / cw,
                    (y1 * h - iy1) / ch,
                    (x2 * w - ix1) / cw,
                    (y2 * h - iy1) / ch,
                )
                inner = tuple(min(1.0, max(0.0, v)) for v in inner)
                patches.append(
                    DefectPatch(b.cls, img[iy1:iy2, ix1:ix2].copy(), img_path.name, inner)
                )
    return patches


def paste_patch(dst: np.ndarray, patch: np.ndarray, x: int, y: int) -> np.ndarray:
    """Blend ``patch`` into ``dst`` with its top-left at (x, y), matching the glaze colour."""
    ph, pw = patch.shape[:2]
    # Full rectangle inset 1 px: an ellipse would cut the ends off diagonal cracks.
    mask = np.zeros((ph, pw), np.uint8)
    mask[1:-1, 1:-1] = 255
    centre = (x + pw // 2, y + ph // 2)
    try:
        return cv2.seamlessClone(patch, dst, mask, centre, cv2.NORMAL_CLONE)
    except cv2.error:
        out = dst.copy()
        alpha = (
            cv2.GaussianBlur(mask, (0, 0), max(1, min(ph, pw) / 8)).astype(np.float32)[..., None]
            / 255
        )
        region = out[y : y + ph, x : x + pw].astype(np.float32)
        out[y : y + ph, x : x + pw] = (patch * alpha + region * (1 - alpha)).astype(np.uint8)
        return out


def aug_copypaste(
    img: np.ndarray,
    boxes: list[Box],
    patches: list[DefectPatch],
    rng: random.Random,
    max_paste: int = 3,
    margin: float = 0.05,
    weights: list[float] | None = None,
) -> tuple[np.ndarray, list[Box]]:
    """Paste 1..max_paste real defect crops onto free areas of the tile.

    ``weights`` (one per patch) biases which patches are picked, e.g. towards rare classes.
    """
    if not patches:
        return img, boxes
    h, w = img.shape[:2]
    out, new_boxes = img, list(boxes)
    for _ in range(rng.randint(1, max_paste)):
        patch = rng.choices(patches, weights)[0] if weights else rng.choice(patches)
        pixels = patch.pixels
        scale = rng.uniform(0.7, 1.3)
        ph, pw = int(pixels.shape[0] * scale), int(pixels.shape[1] * scale)
        fx1, fy1, fx2, fy2 = patch.inner
        if rng.random() < 0.5:
            pixels = cv2.flip(pixels, 1)
            fx1, fx2 = 1 - fx2, 1 - fx1
        if ph < 4 or pw < 4 or ph > h * (1 - 2 * margin) or pw > w * (1 - 2 * margin):
            continue
        pixels = cv2.resize(pixels, (pw, ph))
        for _attempt in range(10):
            x = rng.randint(int(w * margin), int(w * (1 - margin)) - pw)
            y = rng.randint(int(h * margin), int(h * (1 - margin)) - ph)
            region = Box.from_xyxy(patch.cls, x / w, y / h, (x + pw) / w, (y + ph) / h)
            if all(iou(region, b) == 0 for b in new_boxes):
                out = paste_patch(out, pixels, x, y)
                new_boxes.append(
                    Box.from_xyxy(
                        patch.cls,
                        (x + fx1 * pw) / w,
                        (y + fy1 * ph) / h,
                        (x + fx2 * pw) / w,
                        (y + fy2 * ph) / h,
                    )
                )
                break
    return out, new_boxes


def balance_plan(
    images_dir: Path, labels_dir: Path, num_classes: int, max_copies: int = 4
) -> dict[str, int]:
    """Extra augmented copies per image so rare classes catch up (repeat-factor sampling).

    Each class gets a factor ``images of the largest class / images of this class``. An
    image gets ``ceil(max factor of the classes it shows) - 1`` copies, capped at
    ``max_copies``. Clean tiles and images of only the largest class get none. Rare-class
    images that also show a common class raise both, so re-run ``balance`` afterwards.
    """
    per_image: dict[str, set[int]] = {}
    for img_path in sorted(p for p in images_dir.iterdir() if is_image(p)):
        per_image[img_path.name] = {
            b.cls for b in read_labels(labels_dir / f"{img_path.stem}.txt", num_classes)
        }
    counts = Counter(c for found in per_image.values() for c in found)
    if not counts:
        return {name: 0 for name in per_image}
    top = max(counts.values())
    plan = {}
    for name, found in per_image.items():
        factor = max((top / counts[c] for c in found), default=1.0)
        plan[name] = min(max_copies, max(0, math.ceil(factor - 1e-9) - 1))
    return plan


def _apply_op(
    op: str,
    img: np.ndarray,
    boxes: list[Box],
    rng: random.Random,
    patches: list[DefectPatch],
    max_angle: float,
    weights: list[float] | None = None,
) -> tuple[np.ndarray, list[Box]]:
    if op == "glare":
        return aug_glare(img, rng), boxes
    if op == "blur":
        return aug_blur(img, rng), boxes
    if op == "brightness":
        return aug_brightness(img, rng), boxes
    if op == "flip":
        return aug_flip(img, boxes, rng)
    if op == "rotate":
        return aug_rotate(img, boxes, rng, max_angle)
    return aug_copypaste(img, boxes, patches, rng, weights=weights)


def augment_folder(
    images_dir: Path,
    labels_dir: Path,
    out_dir: Path,
    ops: tuple[str, ...] = DEFAULT_OPS,
    copies: int = 1,
    seed: int = 0,
    classes: list[str] | None = None,
    donors: tuple[Path, Path] | None = None,
    paste_classes: tuple[str, ...] = DEFAULT_PASTE_CLASSES,
    max_angle: float = 10.0,
    balance: bool = False,
    max_copies: int = 4,
) -> int:
    """Write augmented copies of every image to ``out_dir/images`` and ``out_dir/labels``.

    By default each image gets ``copies`` variants of every op. With ``balance`` it gets the
    number of variants :func:`balance_plan` gives (rare classes more, clean tiles none), each
    with a random op from ``ops``, and copy-paste prefers patches of rare classes.

    Also writes ``out_dir/augment_manifest.csv`` mapping each output to its source image, so
    augmented copies can be kept in the same split as their source. Augment train only.
    """
    unknown = set(ops) - set(DEFAULT_OPS)
    if unknown:
        raise ValueError(f"unknown ops: {sorted(unknown)}; choose from {DEFAULT_OPS}")
    classes = classes or default_classes()
    rng = random.Random(seed)
    out_images, out_labels = out_dir / "images", out_dir / "labels"
    out_images.mkdir(parents=True, exist_ok=True)
    out_labels.mkdir(parents=True, exist_ok=True)

    patches: list[DefectPatch] = []
    if "copypaste" in ops:
        ids = {classes.index(c) for c in paste_classes if c in classes}
        src_images, src_labels = donors or (images_dir, labels_dir)
        patches = collect_patches(src_images, src_labels, ids, len(classes))
        if not patches:
            log.warning(
                "copypaste: no %s defects found to paste; skipping it", "/".join(paste_classes)
            )

    usable = [op for op in ops if op != "copypaste" or patches]
    if not usable:
        log.warning("no usable augmentation ops left (copypaste needs donor defects)")
    plan: dict[str, int] = {}
    weights: list[float] | None = None
    if balance:
        plan = balance_plan(images_dir, labels_dir, len(classes), max_copies)
        donor_counts = Counter(p.cls for p in patches)
        weights = [1.0 / donor_counts[p.cls] for p in patches] or None

    rows = []
    for img_path in sorted(p for p in images_dir.iterdir() if is_image(p)):
        if not usable or (balance and not plan.get(img_path.name)):
            continue
        img = cv2.imread(str(img_path))
        if img is None:
            log.warning("skipping unreadable %s", img_path)
            continue
        boxes = read_labels(labels_dir / f"{img_path.stem}.txt", len(classes))
        if balance:
            jobs = [
                (f"bal{i}_{op}", op)
                for i, op in enumerate(rng.choice(usable) for _ in range(plan[img_path.name]))
            ]
        else:
            jobs = [(f"{op}{c if copies > 1 else ''}", op) for op in usable for c in range(copies)]
        for suffix, op in jobs:
            out, out_boxes = _apply_op(op, img, boxes, rng, patches, max_angle, weights)
            name = f"{img_path.stem}_{suffix}"
            cv2.imwrite(str(out_images / f"{name}.jpg"), out)
            write_labels(out_labels / f"{name}.txt", out_boxes)
            rows.append({"image": f"{name}.jpg", "source": img_path.name, "op": op})

    with (out_dir / "augment_manifest.csv").open("w", newline="", encoding="utf-8") as fh:
        writer = csv.DictWriter(fh, fieldnames=["image", "source", "op"])
        writer.writeheader()
        writer.writerows(rows)
    return len(rows)


# --------------------------------------------------------------------------- CLI


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="CeraFlaw dataset tools")
    sub = parser.add_subparsers(dest="cmd", required=True)

    val_p = sub.add_parser("validate", help="Check labels, images and split leakage")
    val_p.add_argument("dataset_dir", type=Path)
    val_p.add_argument(
        "--manifest", type=Path, help="CSV with image, tile_id and capture attributes"
    )
    val_p.add_argument(
        "--group-regex", help=r"regex on file stem giving the tile id, e.g. '^(?P<tile>T\d+)_'"
    )
    val_p.add_argument("--min-box-px", type=int, default=4)
    val_p.add_argument("--json", type=Path, help="write the full report here")

    for name in ("balance", "audit"):
        bal_p = sub.add_parser(name, help="Class balance, clean-tile ratio and coverage vs targets")
        bal_p.add_argument("dataset_dir", type=Path)
        bal_p.add_argument("--manifest", type=Path)
        bal_p.add_argument("--group-regex")
        bal_p.add_argument("--min-train-instances", type=int, default=MIN_TRAIN_INSTANCES)
        bal_p.add_argument("--min-test-defect-tiles", type=int, default=MIN_TEST_DEFECT_TILES)
        bal_p.add_argument("--min-negative-ratio", type=float, default=MIN_NEGATIVE_RATIO)
        bal_p.add_argument("--max-imbalance", type=float, default=MAX_IMBALANCE)
        bal_p.add_argument("--strict", action="store_true", help="exit 1 when a target is missed")

    aug_p = sub.add_parser(
        "augment", help="Synthetic glare, blur, rotation, flip, brightness, copy-paste"
    )
    aug_p.add_argument("images_dir", type=Path)
    aug_p.add_argument("labels_dir", type=Path)
    aug_p.add_argument("out_dir", type=Path)
    aug_p.add_argument("--ops", default=",".join(DEFAULT_OPS))
    aug_p.add_argument("--copies", type=int, default=1, help="variants per op per image")
    aug_p.add_argument("--seed", type=int, default=0)
    aug_p.add_argument("--max-angle", type=float, default=10.0)
    aug_p.add_argument(
        "--donor-images", type=Path, help="defect source for copypaste (default: input)"
    )
    aug_p.add_argument("--donor-labels", type=Path)
    aug_p.add_argument("--paste-classes", default=",".join(DEFAULT_PASTE_CLASSES))
    aug_p.add_argument(
        "--balance",
        action="store_true",
        help="oversample rare classes: copies per image from repeat factors, random op each "
        "(--copies is ignored)",
    )
    aug_p.add_argument("--max-copies", type=int, default=4, help="cap per image with --balance")

    spl_p = sub.add_parser("splits", help="Verify the train/val/test split by tile")
    spl_p.add_argument("dataset_dir", type=Path)
    spl_p.add_argument("--manifest", type=Path)
    spl_p.add_argument("--group-regex")
    spl_p.add_argument(
        "--ratios", default="0.70,0.15,0.15", help="target train,val,test share of tiles"
    )
    spl_p.add_argument("--tolerance", type=float, default=SPLIT_TOLERANCE)
    spl_p.add_argument(
        "--augment-manifest", type=Path, help="augment_manifest.csv to check val/test against"
    )
    spl_p.add_argument("--freeze", type=Path, help="write SHA-256 of every test file here")
    spl_p.add_argument(
        "--frozen", type=Path, help="check the test split against a --freeze checksum file"
    )
    spl_p.add_argument("--strict", action="store_true", help="exit 1 on warnings too")

    args = parser.parse_args(argv)
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")
    classes = default_classes()

    if args.cmd == "validate":
        report = validate_dataset(
            args.dataset_dir, classes, args.manifest, args.group_regex, args.min_box_px
        )
        print_validation(report)
        if args.json:
            payload = {
                **{k: v for k, v in asdict(report).items() if k != "issues"},
                "issues": [asdict(i) for i in report.issues],
            }
            args.json.write_text(json.dumps(payload, indent=2), encoding="utf-8")
        return 1 if report.errors else 0

    if args.cmd in {"balance", "audit"}:
        report = balance_dataset(
            args.dataset_dir,
            classes,
            args.manifest,
            args.group_regex,
            args.min_train_instances,
            args.min_test_defect_tiles,
            args.min_negative_ratio,
            args.max_imbalance,
        )
        print_balance(report)
        return 1 if args.strict and report.failures else 0

    if args.cmd == "splits":
        try:
            values = [float(v) for v in args.ratios.split(",")]
        except ValueError:
            parser.error(f"--ratios must be numbers, not {args.ratios!r}")
        if len(values) != 3:
            parser.error("--ratios needs three values: train,val,test")
        if abs(sum(values) - 1.0) > 0.01:
            parser.error(f"--ratios must add up to 1, not {sum(values):.2f}")
        report = verify_splits(
            args.dataset_dir,
            classes,
            args.manifest,
            args.group_regex,
            dict(zip(("train", "val", "test"), values, strict=True)),
            args.tolerance,
            args.augment_manifest,
            args.frozen,
        )
        print_splits(report)
        if args.freeze:
            if report.errors or (args.strict and report.warnings):
                emit("Not freezing: fix the errors (and warnings, with --strict) first.")
                return 1
            sums = split_checksums(args.dataset_dir, "test")
            write_checksums(sums, args.freeze)
            emit(f"Froze {len(sums)} test files to {args.freeze}")
        return 1 if report.errors or (args.strict and report.warnings) else 0

    donors = None
    if args.donor_images:
        donors = (args.donor_images, args.donor_labels or args.donor_images)
    count = augment_folder(
        args.images_dir,
        args.labels_dir,
        args.out_dir,
        ops=tuple(o.strip() for o in args.ops.split(",") if o.strip()),
        copies=args.copies,
        seed=args.seed,
        classes=classes,
        donors=donors,
        paste_classes=tuple(c.strip() for c in args.paste_classes.split(",") if c.strip()),
        max_angle=args.max_angle,
        balance=args.balance,
        max_copies=args.max_copies,
    )
    emit(f"Generated {count} augmented samples in {args.out_dir}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
