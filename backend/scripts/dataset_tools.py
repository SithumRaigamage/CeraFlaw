"""Dataset audit and augmentation utilities for YOLO ceramic tile datasets.

Usage:
    python scripts/dataset_tools.py audit /path/to/yolo_dataset
    python scripts/dataset_tools.py augment /path/to/images /path/to/labels /path/to/out
"""

from __future__ import annotations

import argparse
from collections import Counter
from pathlib import Path

import cv2

from ceraflaw.config import BACKEND_DIR
from ceraflaw.detector import load_classes


def audit_dataset(dataset_dir: Path) -> None:
    classes = load_classes(BACKEND_DIR / "models" / "classes.txt")
    counts: Counter[int] = Counter()
    images = list(dataset_dir.rglob("*.jpg")) + list(dataset_dir.rglob("*.png"))
    labels = list(dataset_dir.rglob("*.txt"))
    missing_labels = 0
    negatives = 0

    for img_path in images:
        lbl_path = img_path.with_suffix(".txt")
        if not lbl_path.exists():
            alt = Path(str(img_path).replace("/images/", "/labels/")).with_suffix(".txt")
            lbl_path = alt
        if not lbl_path.exists():
            missing_labels += 1
            continue
        lines = [line.strip() for line in lbl_path.read_text().splitlines() if line.strip()]
        if not lines:
            negatives += 1
        for line in lines:
            cls_id = int(line.split()[0])
            counts[cls_id] += 1

    print(f"Dataset: {dataset_dir}")
    print(f"Images found: {len(images)}, Label files: {len(labels)}")
    print(f"Missing labels: {missing_labels}, Clean/negative tiles: {negatives}")
    print("\nClass distribution:")
    for idx, name in enumerate(classes):
        print(f"  [{idx}] {name}: {counts[idx]}")


def augment_folder(images_dir: Path, labels_dir: Path, out_dir: Path) -> None:
    out_images = out_dir / "images"
    out_labels = out_dir / "labels"
    out_images.mkdir(parents=True, exist_ok=True)
    out_labels.mkdir(parents=True, exist_ok=True)

    count = 0
    for img_path in sorted(images_dir.glob("*")):
        if img_path.suffix.lower() not in {".jpg", ".jpeg", ".png"}:
            continue
        img = cv2.imread(str(img_path))
        if img is None:
            continue
        lbl_path = labels_dir / f"{img_path.stem}.txt"
        lbl_text = lbl_path.read_text() if lbl_path.exists() else ""

        variants = {
            "bright": cv2.convertScaleAbs(img, alpha=1.18, beta=18),
            "dim": cv2.convertScaleAbs(img, alpha=0.82, beta=-15),
            "blur": cv2.GaussianBlur(img, (5, 5), 0),
            "hflip": cv2.flip(img, 1),
        }
        for suffix, aug_img in variants.items():
            cv2.imwrite(str(out_images / f"{img_path.stem}_{suffix}.jpg"), aug_img)
            if suffix == "hflip" and lbl_text:
                flipped_lines = []
                for line in lbl_text.splitlines():
                    parts = line.split()
                    if len(parts) == 5:
                        cx = 1.0 - float(parts[1])
                        flipped_lines.append(f"{parts[0]} {cx:.6f} {parts[2]} {parts[3]} {parts[4]}")
                (out_labels / f"{img_path.stem}_{suffix}.txt").write_text("\n".join(flipped_lines))
            else:
                (out_labels / f"{img_path.stem}_{suffix}.txt").write_text(lbl_text)
            count += 1
    print(f"Generated {count} augmented samples in {out_dir}")


def main() -> None:
    parser = argparse.ArgumentParser(description="CeraFlaw dataset audit and augmentation tools")
    sub = parser.add_subparsers(dest="cmd", required=True)

    audit_p = sub.add_parser("audit", help="Audit a YOLO dataset folder")
    audit_p.add_argument("dataset_dir", type=Path)

    aug_p = sub.add_parser("augment", help="Generate lighting/blur/flip augmentations")
    aug_p.add_argument("images_dir", type=Path)
    aug_p.add_argument("labels_dir", type=Path)
    aug_p.add_argument("out_dir", type=Path)

    args = parser.parse_args()
    if args.cmd == "audit":
        audit_dataset(args.dataset_dir)
    elif args.cmd == "augment":
        augment_folder(args.images_dir, args.labels_dir, args.out_dir)


if __name__ == "__main__":
    main()
