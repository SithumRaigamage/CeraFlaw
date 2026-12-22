"""Tests for scripts/dataset_tools.py and scripts/yolo_dataset.py (no model needed)."""

from __future__ import annotations

import csv
from pathlib import Path

import cv2
import numpy as np
import pytest

from scripts import dataset_tools as dt
from scripts.yolo_dataset import Box, discover, parse_label_text, read_labels, write_labels

CLASSES = ["edge-chipping", "surface-defect", "line/crack"]


def tile_image(seed: int, size: tuple[int, int] = (120, 160)) -> np.ndarray:
    """A grey tile with a unique random texture, so images don't hash as duplicates."""
    rng = np.random.default_rng(seed)
    img = np.full((*size, 3), 180, np.uint8)
    noise = rng.integers(-40, 40, size=(size[0] // 8, size[1] // 8, 1))
    img = np.clip(img + cv2.resize(noise.astype(np.int16), (size[1], size[0]))[..., None], 0, 255)
    return img.astype(np.uint8)


def add_sample(root: Path, split: str, name: str, seed: int, label: str | None) -> Path:
    img_path = root / "images" / split / f"{name}.jpg"
    img_path.parent.mkdir(parents=True, exist_ok=True)
    cv2.imwrite(str(img_path), tile_image(seed))
    if label is not None:
        lbl = root / "labels" / split / f"{name}.txt"
        lbl.parent.mkdir(parents=True, exist_ok=True)
        lbl.write_text(label)
    return img_path


# ---------------------------------------------------------------- labels


def test_parse_label_text_reports_each_bad_line():
    text = "\n".join(
        [
            "0 0.5 0.5 0.2 0.2",  # ok
            "3 0.5 0.5 0.2 0.2",  # class out of range
            "1 1.5 0.5 0.2 0.2",  # not normalised
            "1 0.5 0.5 0 0.2",  # zero size
            "2 0.5 0.5",  # too few fields
            "x 0.5 0.5 0.2 0.2",  # not a number
            "1.5 0.5 0.5 0.2 0.2",  # fractional class
        ]
    )
    boxes, problems = parse_label_text(text, 3)
    assert boxes == [Box(0, 0.5, 0.5, 0.2, 0.2)]
    assert len(problems) == 6
    assert "class id 3" in problems[0]


def test_write_and_read_labels_round_trip(tmp_path):
    boxes = [Box(1, 0.25, 0.5, 0.1, 0.2), Box(2, 0.75, 0.5, 0.05, 0.4)]
    write_labels(tmp_path / "a.txt", boxes)
    assert read_labels(tmp_path / "a.txt", 3) == boxes
    write_labels(tmp_path / "clean.txt", [])
    assert (tmp_path / "clean.txt").read_text() == ""


def test_discover_finds_splits_and_labels(tmp_path):
    add_sample(tmp_path, "train", "a", 1, "0 0.5 0.5 0.2 0.2")
    add_sample(tmp_path, "valid", "b", 2, "")
    add_sample(tmp_path, "test", "c", 3, None)
    samples = {s.image.stem: s for s in discover(tmp_path)}
    assert samples["a"].split == "train" and samples["a"].label is not None
    assert samples["b"].split == "val"
    assert samples["c"].label is None


# ---------------------------------------------------------------- validate


def test_validate_clean_dataset_has_no_errors(tmp_path):
    add_sample(tmp_path, "train", "t1", 1, "1 0.5 0.5 0.2 0.2")
    add_sample(tmp_path, "train", "t2", 2, "")
    add_sample(tmp_path, "test", "t3", 3, "2 0.3 0.3 0.1 0.4")
    report = dt.validate_dataset(tmp_path, CLASSES)
    assert report.errors == []
    assert report.images == 3 and report.negatives == 1 and report.boxes == 2


def test_validate_flags_missing_and_bad_labels(tmp_path):
    add_sample(tmp_path, "train", "ok", 1, "0 0.5 0.5 0.2 0.2")
    add_sample(tmp_path, "train", "nolabel", 2, None)
    add_sample(tmp_path, "train", "bad", 3, "7 0.5 0.5 0.2 0.2")
    codes = {i.code for i in dt.validate_dataset(tmp_path, CLASSES).errors}
    assert codes == {"missing-label", "bad-label"}


def test_validate_flags_tiny_duplicate_and_orphan(tmp_path):
    add_sample(
        tmp_path, "train", "a", 1, "1 0.5 0.5 0.01 0.01\n0 0.3 0.3 0.2 0.2\n0 0.3 0.3 0.2 0.2"
    )
    orphan = tmp_path / "labels" / "train" / "ghost.txt"
    orphan.write_text("0 0.5 0.5 0.1 0.1")
    codes = {i.code for i in dt.validate_dataset(tmp_path, CLASSES).warnings}
    assert {"tiny-box", "duplicate-box", "orphan-label"} <= codes


def test_validate_flags_exact_duplicate_across_splits(tmp_path):
    add_sample(tmp_path, "train", "x", 5, "")
    add_sample(tmp_path, "test", "x_copy", 5, "")
    codes = {i.code for i in dt.validate_dataset(tmp_path, CLASSES).errors}
    assert "leak-exact-duplicate" in codes


def test_validate_flags_same_tile_in_two_splits(tmp_path):
    add_sample(tmp_path, "train", "T001_v1", 1, "")
    add_sample(tmp_path, "test", "T001_v2", 2, "")
    add_sample(tmp_path, "test", "T002_v1", 3, "")
    report = dt.validate_dataset(tmp_path, CLASSES, group_regex=r"^(?P<tile>T\d+)_")
    leaks = [i for i in report.errors if i.code == "leak-tile"]
    assert [i.path for i in leaks] == ["T001"]


def test_validate_cli_exit_code(tmp_path):
    add_sample(tmp_path, "train", "nolabel", 2, None)
    assert dt.main(["validate", str(tmp_path), "--json", str(tmp_path / "r.json")]) == 1
    assert (tmp_path / "r.json").exists()


def test_near_duplicate_pairs_uses_hamming_distance():
    hashes = [(0, 0b0), (1, 0b111), (2, (1 << 64) - 1)]
    assert dt._near_duplicate_pairs(hashes, 4) == {(0, 1)}


# ---------------------------------------------------------------- balance


def test_balance_counts_and_targets(tmp_path):
    add_sample(tmp_path, "train", "a", 1, "0 0.5 0.5 0.3 0.3\n0 0.2 0.2 0.01 0.01")
    add_sample(tmp_path, "train", "b", 2, "1 0.5 0.5 0.2 0.2")
    add_sample(tmp_path, "train", "c", 3, "")
    add_sample(tmp_path, "test", "d", 4, "2 0.5 0.5 0.02 0.5")
    manifest = tmp_path / "m.csv"
    with manifest.open("w", newline="") as fh:
        writer = csv.writer(fh)
        writer.writerow(["image", "tile_id", "glaze"])
        writer.writerows(
            [["a.jpg", "T1", "matte"], ["b.jpg", "T2", "glossy"], ["c.jpg", "T3", "matte"]]
        )
    report = dt.balance_dataset(
        tmp_path, CLASSES, manifest, min_train_instances=2, min_test_defect_tiles=1
    )
    train = report.splits["train"]
    assert train.instances[0] == 2 and train.instances[1] == 1 and train.instances[2] == 0
    assert train.images_with_class[0] == 1
    assert train.size_buckets[0]["small"] == 1 and train.size_buckets[0]["large"] == 1
    assert train.negatives == 1 and train.attributes["glaze"]["matte"] == 2
    assert len(report.splits["test"].defect_tiles) == 1
    assert any("surface-defect has 1" in f for f in report.failures)
    assert any("line/crack has 0" in f for f in report.failures)
    assert any("test: clean tiles are 0%" in f for f in report.failures)
    assert report.oversample_factors()["surface-defect"] == 1.0


def test_balance_requires_a_test_split(tmp_path):
    add_sample(tmp_path, "train", "a", 1, "0 0.5 0.5 0.3 0.3")
    report = dt.balance_dataset(tmp_path, CLASSES, min_train_instances=0)
    assert any("no test split" in f for f in report.failures)
    assert dt.main(["audit", str(tmp_path)]) == 0
    assert dt.main(["balance", str(tmp_path), "--strict"]) == 1


# ---------------------------------------------------------------- augment


def test_flip_and_rotate90_move_boxes_exactly():
    img = np.zeros((100, 200, 3), np.uint8)
    img[10:30, 20:60] = 255  # box at x 20-60, y 10-30
    box = Box(1, 40 / 200, 20 / 100, 40 / 200, 20 / 100)

    assert dt.flip_boxes([box], horizontal=True)[0] == pytest.approx(Box(1, 0.8, 0.2, 0.2, 0.2))
    assert dt.flip_boxes([box], horizontal=False)[0] == pytest.approx(Box(1, 0.2, 0.8, 0.2, 0.2))

    rotated, [rbox] = dt.rotate90(img, [box], 1)
    assert rotated.shape == (200, 100, 3)
    h, w = rotated.shape[:2]
    x1, y1, x2, y2 = rbox.xyxy
    patch = rotated[int(y1 * h) + 1 : int(y2 * h) - 1, int(x1 * w) + 1 : int(x2 * w) - 1]
    assert patch.min() == 255  # the white defect is inside the transformed box


def test_rotate_small_keeps_frame_and_drops_lost_boxes():
    img = np.zeros((100, 100, 3), np.uint8)
    inside = Box(0, 0.5, 0.5, 0.2, 0.2)
    corner = Box(0, 0.02, 0.02, 0.04, 0.04)
    out, boxes = dt.rotate_small(img, [inside, corner], 45)
    assert out.shape == img.shape
    assert len(boxes) == 1
    assert boxes[0].w > inside.w  # enclosing box of a rotated square grows


def test_glare_blur_brightness_keep_shape():
    import random

    img = tile_image(1)
    rng = random.Random(0)
    for fn in (dt.aug_glare, dt.aug_blur, dt.aug_brightness):
        out = fn(img, rng)
        assert out.shape == img.shape and out.dtype == np.uint8
    assert dt.aug_glare(img, random.Random(1)).mean() > img.mean()


def test_copypaste_adds_non_overlapping_boxes():
    import random

    img = tile_image(2, (300, 400))
    existing = [Box(1, 0.5, 0.5, 0.1, 0.1)]
    patch = dt.DefectPatch(2, np.zeros((30, 10, 3), np.uint8), "src.jpg")
    out, boxes = dt.aug_copypaste(img, existing, [patch], random.Random(3), max_paste=3)
    assert out.shape == img.shape
    assert boxes[0] == existing[0] and len(boxes) > 1
    new = boxes[1:]
    assert all(b.cls == 2 for b in new)
    from scripts.yolo_dataset import iou

    assert all(iou(a, b) == 0 for i, a in enumerate(boxes) for b in boxes[i + 1 :])


def test_augment_folder_writes_images_labels_and_manifest(tmp_path):
    images, labels = tmp_path / "images", tmp_path / "labels"
    images.mkdir()
    labels.mkdir()
    cv2.imwrite(str(images / "t1.jpg"), tile_image(1, (200, 200)))
    (labels / "t1.txt").write_text("1 0.5 0.5 0.2 0.2\n0 0.05 0.5 0.08 0.2\n")
    cv2.imwrite(str(images / "clean.jpg"), tile_image(2, (200, 200)))
    (labels / "clean.txt").write_text("")
    out = tmp_path / "out"

    count = dt.augment_folder(images, labels, out, classes=CLASSES, seed=1)

    assert count == 2 * len(dt.DEFAULT_OPS)
    assert len(list((out / "images").glob("*.jpg"))) == count
    pasted = read_labels(out / "labels" / "clean_copypaste.txt", 3)
    assert pasted and all(b.cls == 1 for b in pasted)  # only surface-defect donors; no edge chips
    assert read_labels(out / "labels" / "t1_glare.txt", 3) == read_labels(labels / "t1.txt", 3)
    with (out / "augment_manifest.csv").open() as fh:
        rows = list(csv.DictReader(fh))
    assert {r["source"] for r in rows} == {"t1.jpg", "clean.jpg"}


def test_augment_rejects_unknown_ops(tmp_path):
    with pytest.raises(ValueError, match="unknown ops"):
        dt.augment_folder(tmp_path, tmp_path, tmp_path / "o", ops=("sparkle",), classes=CLASSES)


def test_collect_patches_label_is_the_defect_not_the_margin(tmp_path):
    img = np.full((200, 200, 3), 180, np.uint8)
    cv2.line(img, (100, 50), (100, 150), (40, 40, 40), 2)
    cv2.imwrite(str(tmp_path / "a.jpg"), img)
    (tmp_path / "a.txt").write_text("2 0.5 0.5 0.02 0.5\n")
    [patch] = dt.collect_patches(tmp_path, tmp_path, {2}, 3)
    ph, pw = patch.pixels.shape[:2]
    assert pw > 0.02 * 200 + 10  # crop has a margin around the thin crack
    fx1, fy1, fx2, fy2 = patch.inner
    assert (fx2 - fx1) * pw == pytest.approx(4, abs=1)
    assert (fy2 - fy1) * ph == pytest.approx(100, abs=1)


# ---------------------------------------------------------------- splits


def make_split_dataset(root: Path) -> None:
    """60/20/20 by tile; each split is a quarter clean and a quarter of each class."""
    seed = 100
    for split, n in (("train", 12), ("val", 4), ("test", 4)):
        for i in range(n):
            seed += 1
            label = f"{i % 4 - 1} 0.5 0.5 0.2 0.2" if i % 4 else ""
            add_sample(root, split, f"{split}_{i}", seed, label)


def test_verify_splits_clean_dataset_has_no_errors(tmp_path):
    make_split_dataset(tmp_path)
    report = dt.verify_splits(tmp_path, CLASSES, tolerance=0.2)
    assert report.tiles == {"train": 12, "val": 4, "test": 4}
    assert not report.errors
    assert dt.main(["splits", str(tmp_path), "--tolerance", "0.5"]) == 0


def test_verify_splits_flags_missing_split_class_and_ratio(tmp_path):
    for i in range(6):
        add_sample(tmp_path, "train", f"t{i}", i + 1, "0 0.5 0.5 0.2 0.2")
    add_sample(tmp_path, "val", "v0", 50, "0 0.5 0.5 0.2 0.2")
    add_sample(tmp_path, "loose", "x", 60, "")  # outside any split folder
    report = dt.verify_splits(tmp_path, CLASSES)
    codes = {(i.code, i.path) for i in report.issues}
    assert ("missing-split", "test") in codes
    assert any(i.code == "no-split" for i in report.errors)
    assert any(i.code == "class-missing" and "surface-defect" in i.detail for i in report.errors)
    assert any(i.code == "split-ratio" and i.path == "train" for i in report.warnings)


def test_verify_splits_flags_unstratified_and_tile_leak(tmp_path):
    make_split_dataset(tmp_path)
    for i in range(3):  # val becomes mostly line/crack
        add_sample(tmp_path, "val", f"extra{i}", 300 + i, "2 0.5 0.5 0.2 0.2")
    add_sample(tmp_path, "test", "T9_b", 400, "1 0.5 0.5 0.2 0.2")
    add_sample(tmp_path, "train", "T9_a", 401, "1 0.5 0.5 0.2 0.2")
    report = dt.verify_splits(tmp_path, CLASSES, group_regex=r"^(?P<tile>T\d+)_", tolerance=0.1)
    assert any(i.code == "not-stratified" and "line/crack" in i.detail for i in report.warnings)
    assert any(i.code == "leak-tile" and i.path == "T9" for i in report.errors)


def test_verify_splits_catches_augmented_copies_in_eval(tmp_path):
    make_split_dataset(tmp_path)
    add_sample(tmp_path, "test", "train_1_glare", 500, "1 0.5 0.5 0.2 0.2")
    assert any(i.code == "looks-augmented" for i in dt.verify_splits(tmp_path, CLASSES).warnings)
    manifest = tmp_path / "augment_manifest.csv"
    manifest.write_text(
        "image,source,op\ntrain_1_glare.jpg,train_1.jpg,glare\nx_blur.jpg,val_1.jpg,blur\n"
    )
    codes = {i.code for i in dt.verify_splits(tmp_path, CLASSES, augment_manifest=manifest).errors}
    assert {"augmented-in-eval", "augment-source-leak"} <= codes


def test_splits_freeze_then_detect_changes(tmp_path):
    make_split_dataset(tmp_path)
    sums = tmp_path / "test.sha256"
    assert dt.main(["splits", str(tmp_path), "--tolerance", "0.5", "--freeze", str(sums)]) == 0
    assert len(sums.read_text().splitlines()) == 8  # 4 images + 4 labels
    assert not dt.verify_splits(tmp_path, CLASSES, tolerance=0.5, frozen=sums).errors

    (tmp_path / "labels" / "test" / "test_1.txt").write_text("2 0.4 0.4 0.1 0.1\n")
    add_sample(tmp_path, "test", "new", 900, "")
    report = dt.verify_splits(tmp_path, CLASSES, tolerance=0.5, frozen=sums)
    changed = {i.detail for i in report.errors if i.code == "frozen-test-changed"}
    assert changed == {"content changed since freezing", "added to the frozen test split"}
    assert dt.main(["splits", str(tmp_path), "--tolerance", "0.5", "--frozen", str(sums)]) == 1


# ---------------------------------------------------------------- imbalance warnings


def test_balance_warns_about_imbalance_in_every_split_and_small_boxes(tmp_path):
    for i in range(8):
        add_sample(tmp_path, "train", f"e{i}", i + 1, "0 0.5 0.5 0.3 0.3")
    add_sample(tmp_path, "train", "s0", 20, "1 0.5 0.5 0.01 0.01")
    add_sample(tmp_path, "val", "v0", 30, "0 0.5 0.5 0.3 0.3\n0 0.2 0.2 0.3 0.3")
    add_sample(tmp_path, "val", "v1", 31, "0 0.6 0.6 0.3 0.3\n1 0.2 0.8 0.1 0.1")
    report = dt.balance_dataset(tmp_path, CLASSES, min_train_instances=0, max_imbalance=1.5)
    text = "\n".join(report.warnings)
    assert "train: surface-defect has 1 instances, 8.0x fewer than edge-chipping" in text
    assert "augment --balance (repeat factor ~x8)" in text
    assert "train: no line/crack instances" in text
    assert "val: surface-defect has 1 instances, 3.0x fewer" in text
    assert "never augment val/test" in text
    assert "100% of surface-defect boxes are small" in text


# ---------------------------------------------------------------- balanced augment


def make_imbalanced_folder(root: Path) -> tuple[Path, Path]:
    images, labels = root / "images", root / "labels"
    images.mkdir()
    labels.mkdir()
    rows = {f"e{i}": "0 0.05 0.5 0.08 0.2" for i in range(6)}
    rows.update({"s0": "1 0.5 0.5 0.2 0.2", "s1": "1 0.4 0.4 0.2 0.2", "c0": ""})
    rows["l0"] = "2 0.5 0.5 0.03 0.5"
    for seed, (name, label) in enumerate(rows.items()):
        cv2.imwrite(str(images / f"{name}.jpg"), tile_image(seed, (200, 200)))
        (labels / f"{name}.txt").write_text(label)
    return images, labels


def test_balance_plan_gives_rare_classes_more_copies(tmp_path):
    images, labels = make_imbalanced_folder(tmp_path)
    plan = dt.balance_plan(images, labels, 3, max_copies=4)
    assert plan["e0.jpg"] == 0 and plan["c0.jpg"] == 0  # majority class and clean tile
    assert plan["s0.jpg"] == 2  # 6 / 2 = x3 -> 2 extra
    assert plan["l0.jpg"] == 4  # 6 / 1 = x6, capped at 4
    assert dt.balance_plan(images, labels, 3, max_copies=10)["l0.jpg"] == 5


def test_augment_balance_only_oversamples_rare_images(tmp_path):
    images, labels = make_imbalanced_folder(tmp_path)
    out = tmp_path / "out"
    count = dt.augment_folder(
        images,
        labels,
        out,
        ops=("glare", "flip", "copypaste"),
        classes=CLASSES,
        seed=3,
        balance=True,
    )
    assert count == 2 + 2 + 4
    with (out / "augment_manifest.csv").open() as fh:
        rows = list(csv.DictReader(fh))
    assert {r["source"] for r in rows} == {"s0.jpg", "s1.jpg", "l0.jpg"}
    assert all(r["image"].split("_")[1].startswith("bal") for r in rows)
    assert dt.AUGMENTED_NAME.search(Path(rows[0]["image"]).stem)


def test_copypaste_weights_pick_the_weighted_patch():
    import random

    img = tile_image(4, (300, 400))
    common = dt.DefectPatch(1, np.zeros((20, 20, 3), np.uint8), "a.jpg")
    rare = dt.DefectPatch(2, np.zeros((20, 20, 3), np.uint8), "b.jpg")
    _, boxes = dt.aug_copypaste(
        img, [], [common, rare], random.Random(0), max_paste=3, weights=[0.0, 1.0]
    )
    assert boxes and all(b.cls == 2 for b in boxes)


def test_augment_balance_with_no_usable_op_writes_nothing(tmp_path):
    images, labels = make_imbalanced_folder(tmp_path)
    # copypaste only, but no donor of the paste classes: nothing usable is left
    count = dt.augment_folder(
        images,
        labels,
        tmp_path / "out",
        ops=("copypaste",),
        classes=CLASSES,
        balance=True,
        paste_classes=("none",),
    )
    assert count == 0


def test_verify_splits_same_source_name_in_train_and_eval_is_only_a_warning(tmp_path):
    make_split_dataset(tmp_path)
    add_sample(tmp_path, "train", "dup", 700, "1 0.5 0.5 0.2 0.2")
    add_sample(tmp_path, "test", "dup", 701, "1 0.5 0.5 0.2 0.2")
    manifest = tmp_path / "augment_manifest.csv"
    manifest.write_text("image,source,op\ndup_glare.jpg,dup.jpg,glare\n")
    report = dt.verify_splits(tmp_path, CLASSES, augment_manifest=manifest)
    assert not any(i.code == "augment-source-leak" for i in report.errors)
    assert any(i.code == "ambiguous-source" for i in report.warnings)


def test_flat_dataset_imbalance_hint_suggests_augment(tmp_path):
    for i in range(4):
        add_sample(tmp_path, "", f"e{i}", i + 1, "0 0.5 0.5 0.3 0.3")
    add_sample(tmp_path, "", "s0", 9, "1 0.5 0.5 0.3 0.3")
    report = dt.balance_dataset(tmp_path, CLASSES, min_train_instances=0, max_imbalance=2)
    assert any("all: surface-defect" in w and "augment --balance" in w for w in report.warnings)


def test_splits_cli_rejects_bad_ratios(tmp_path):
    for bad in ("a,b,c", "0.5,0.5,0.5"):
        with pytest.raises(SystemExit):
            dt.main(["splits", str(tmp_path), "--ratios", bad])
