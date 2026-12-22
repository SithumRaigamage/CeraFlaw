---
name: audit-dataset
description: Audit and improve the CeraFlaw tile-defect training dataset - class balance, label quality, leakage between splits, and augmentation plan. Use before retraining, when model accuracy is low, or when asked to check, clean, augment or document the dataset.
---

# Audit the training dataset

The dataset is not stored in this repository. Ask where it is (path or Roboflow /
Hugging Face export) and work on a copy. Expect Ultralytics YOLO format: `data.yaml`,
`images/{train,val,test}`, `labels/{train,val,test}` with one `class cx cy w h` line per box.

Most checks below are scripted in `backend/scripts/dataset_tools.py` (run from
`backend/` with `PYTHONPATH=.`; commands in `docs/ml/dataset-card.md`): `validate` (label
quality, leakage), `splits` (split ratios, stratification, classes per split, augmented
copies in val/test, `--freeze` / `--frozen` test checksums), `balance` (counts and
imbalance warnings) and `augment --balance` (oversample rare classes on train). Run them
before writing ad-hoc scripts.

1. **Class map.** Check `names` in `data.yaml` matches `backend/models/classes.txt` line
   by line (0 `edge-chipping`, 1 `surface-defect`, 2 `line/crack`). A mismatch silently
   breaks counting.
2. **Counts per split**: images, boxes, boxes per class, background-only images. Flag any
   class under ~15% of boxes or under ~500 instances; line/crack is usually the gap.
3. **Label quality** (script it; don't eyeball thousands of files):
   - empty or unparsable label files, class IDs out of range, coordinates outside 0..1,
     zero-area or tiny boxes (< 4 px at 640), duplicate boxes (IoU > 0.9).
   - images without a label file and labels without an image.
   - sample 20 images per class and render boxes to `runs/audit/` for a human to check.
4. **Leakage.** Find near-duplicate images across train/val/test (perceptual hash, e.g.
   `imagehash.phash` distance <= 4). Frames from the same video or tile must stay in
   one split. Leakage makes mAP look better than it is.
5. **Coverage** against the factory floor: glaze types (plain, patterned, marble-look),
   lighting, camera angle, tile sizes, conveyor background. List what is missing.
6. **Augmentation plan.** Prefer real data for missing classes. Then Ultralytics
   built-ins (`hsv_*`, `degrees`, `fliplr`, `flipud`, `mosaic`, `copy_paste` for small
   defects). Avoid augmentations that create fake defects (heavy blur, JPEG artefacts
   on hairline cracks). Never augment val/test.
7. **Document** in `docs/ml/model-card.md` (the "training dataset" section is marked to
   be filled): source, licence, size, class balance per split, known gaps, dataset
   version or hash. Don't invent numbers you didn't measure.
8. **Report** a short table of findings by severity and the next three fixes, then hand
   over to `/benchmark-model` after retraining.

Keep audit scripts out of `backend/ceraflaw/`. If they are worth keeping, put them in
`backend/scripts/` with a test or a usage note, and keep any new dependency in
`requirements-dev.txt`, not the runtime requirements.
