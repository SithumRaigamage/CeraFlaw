"""Shared helpers for reading YOLO-format CeraFlaw datasets.

A dataset is a folder of images with one YOLO ``.txt`` label file per image, either in
the Ultralytics layout (``images/<split>/x.jpg`` + ``labels/<split>/x.txt``) or with the
label next to the image. An empty label file means "clean tile, checked by a labeller";
a missing label file means "not labelled yet", and the two are never treated as equal.

An optional manifest CSV adds per-image metadata. It must have an ``image`` column
(file name or path relative to the dataset root) and may have ``tile_id`` plus any
capture attributes (``glaze``, ``finish``, ``lighting``, ``line``, ``camera``...).
"""

from __future__ import annotations

import csv
import math
import re
from collections.abc import Iterable
from dataclasses import dataclass
from pathlib import Path

import cv2
import numpy as np

from ceraflaw.config import BACKEND_DIR
from ceraflaw.detector import load_classes

IMAGE_SUFFIXES = {".jpg", ".jpeg", ".png", ".bmp", ".tif", ".tiff", ".webp"}
SPLIT_NAMES = {"train": "train", "val": "val", "valid": "val", "validation": "val", "test": "test"}


@dataclass(frozen=True)
class Box:
    """One YOLO box in normalised centre format."""

    cls: int
    cx: float
    cy: float
    w: float
    h: float
    conf: float = 1.0

    @property
    def xyxy(self) -> tuple[float, float, float, float]:
        return (
            self.cx - self.w / 2,
            self.cy - self.h / 2,
            self.cx + self.w / 2,
            self.cy + self.h / 2,
        )

    @property
    def area(self) -> float:
        return self.w * self.h

    def to_line(self, with_conf: bool = False) -> str:
        line = f"{self.cls} {self.cx:.6f} {self.cy:.6f} {self.w:.6f} {self.h:.6f}"
        return f"{line} {self.conf:.4f}" if with_conf else line

    @classmethod
    def from_xyxy(
        cls, class_id: int, x1: float, y1: float, x2: float, y2: float, conf: float = 1.0
    ):
        return cls(class_id, (x1 + x2) / 2, (y1 + y2) / 2, x2 - x1, y2 - y1, conf)


@dataclass(frozen=True)
class Sample:
    image: Path
    label: Path | None
    split: str


def default_classes() -> list[str]:
    return load_classes(BACKEND_DIR / "models" / "classes.txt")


def is_image(path: Path) -> bool:
    return path.is_file() and path.suffix.lower() in IMAGE_SUFFIXES


def label_path_for(image: Path) -> Path | None:
    """Find the label for an image: ``.../images/...`` -> ``.../labels/...``, else alongside."""
    parts = list(image.parts)
    for i in range(len(parts) - 1, -1, -1):
        if parts[i] == "images":
            candidate = Path(*parts[:i], "labels", *parts[i + 1 :]).with_suffix(".txt")
            if candidate.exists():
                return candidate
            break
    sibling = image.with_suffix(".txt")
    return sibling if sibling.exists() else None


def split_of(path: Path, root: Path) -> str:
    try:
        rel = path.relative_to(root)
    except ValueError:
        rel = path
    for part in rel.parts[:-1]:
        if part.lower() in SPLIT_NAMES:
            return SPLIT_NAMES[part.lower()]
    return "all"


def discover(root: Path, split: str | None = None) -> list[Sample]:
    """List every image under ``root`` with its label file (or None) and split name."""
    samples = []
    for image in sorted(p for p in root.rglob("*") if is_image(p)):
        sample = Sample(image, label_path_for(image), split_of(image, root))
        if split is None or sample.split == split:
            samples.append(sample)
    return samples


def parse_label_text(
    text: str, num_classes: int, with_conf: bool = False
) -> tuple[list[Box], list[str]]:
    """Parse YOLO label text. Returns valid boxes and a list of problems (one per bad line)."""
    boxes: list[Box] = []
    problems: list[str] = []
    expected = (6,) if with_conf else (5,)
    for lineno, raw in enumerate(text.splitlines(), start=1):
        line = raw.strip()
        if not line:
            continue
        parts = line.split()
        if len(parts) not in expected:
            problems.append(f"line {lineno}: expected {expected[0]} fields, got {len(parts)}")
            continue
        try:
            cls_f = float(parts[0])
            values = [float(v) for v in parts[1:]]
        except ValueError:
            problems.append(f"line {lineno}: non-numeric value")
            continue
        if not cls_f.is_integer() or not 0 <= cls_f < num_classes:
            problems.append(f"line {lineno}: class id {parts[0]} not in 0..{num_classes - 1}")
            continue
        if not all(math.isfinite(v) for v in values):
            problems.append(f"line {lineno}: non-finite coordinate")
            continue
        cx, cy, w, h = values[:4]
        if not all(0.0 <= v <= 1.0 for v in (cx, cy, w, h)):
            problems.append(f"line {lineno}: coordinates must be normalised to 0..1")
            continue
        if w <= 0 or h <= 0:
            problems.append(f"line {lineno}: zero-size box")
            continue
        conf = values[4] if with_conf else 1.0
        boxes.append(Box(int(cls_f), cx, cy, w, h, conf))
    return boxes, problems


def read_labels(path: Path | None, num_classes: int, with_conf: bool = False) -> list[Box]:
    if path is None or not path.exists():
        return []
    boxes, _ = parse_label_text(path.read_text(encoding="utf-8"), num_classes, with_conf)
    return boxes


def write_labels(path: Path, boxes: Iterable[Box], with_conf: bool = False) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    text = "\n".join(b.to_line(with_conf) for b in boxes)
    path.write_text(text + ("\n" if text else ""), encoding="utf-8")


def iou(a: Box, b: Box) -> float:
    ax1, ay1, ax2, ay2 = a.xyxy
    bx1, by1, bx2, by2 = b.xyxy
    iw = max(0.0, min(ax2, bx2) - max(ax1, bx1))
    ih = max(0.0, min(ay2, by2) - max(ay1, by1))
    inter = iw * ih
    union = a.area + b.area - inter
    return inter / union if union > 0 else 0.0


def dhash(image: np.ndarray, size: int = 8) -> int:
    """64-bit difference hash: near-identical images give hashes a few bits apart."""
    gray = cv2.cvtColor(image, cv2.COLOR_BGR2GRAY) if image.ndim == 3 else image
    small = cv2.resize(gray, (size + 1, size), interpolation=cv2.INTER_AREA)
    bits = (small[:, 1:] > small[:, :-1]).flatten()
    return int("".join("1" if b else "0" for b in bits), 2)


def load_manifest(path: Path | None) -> dict[str, dict[str, str]]:
    """Read the manifest CSV into ``{image key: row}``. Keys are both the name and the rel path."""
    if path is None:
        return {}
    rows: dict[str, dict[str, str]] = {}
    with path.open(newline="", encoding="utf-8") as fh:
        reader = csv.DictReader(fh)
        if reader.fieldnames is None or "image" not in reader.fieldnames:
            raise ValueError(f"{path}: manifest needs an 'image' column")
        for row in reader:
            key = row["image"].strip()
            rows[key] = row
            rows.setdefault(Path(key).name, row)
    return rows


def manifest_row(manifest: dict[str, dict[str, str]], image: Path, root: Path) -> dict[str, str]:
    try:
        rel = image.relative_to(root).as_posix()
    except ValueError:
        rel = image.name
    return manifest.get(rel) or manifest.get(image.name) or {}


def tile_id_for(
    image: Path,
    root: Path,
    manifest: dict[str, dict[str, str]] | None = None,
    group_regex: str | None = None,
) -> str:
    """Which physical tile an image shows: manifest ``tile_id``, else regex group, else stem."""
    if manifest:
        row = manifest_row(manifest, image, root)
        if row.get("tile_id"):
            return row["tile_id"].strip()
    if group_regex:
        match = re.search(group_regex, image.stem)
        if match:
            return match.group("tile") if "tile" in match.groupdict() else match.group(1)
    return image.stem
