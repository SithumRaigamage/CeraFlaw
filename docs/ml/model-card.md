# Model card: CeraFlaw defect detector

## Summary

| | |
|---|---|
| Task | Object detection of ceramic tile defects |
| Architecture | Ultralytics YOLOv8 |
| Default weights | `backend/models/model_n.pt` (YOLOv8n) |
| Classes (`models/classes.txt`) | 0 `edge-chipping`, 1 `surface-defect`, 2 `line/crack` |
| Input | BGR frame resized to 1024x768 by CeraFlaw, then letterboxed to 640 by YOLO |
| Output | Boxes `(x1, y1, x2, y2, confidence, class_id)` above `CERAFLAW_CONFIDENCE` (default 0.25) |
| Training | 100 epochs, batch 16, image size 640 (from the checkpoints' training arguments) |
| Framework version at training | Ultralytics 8.1.16 to 8.1.29 |

## Available weights

Metrics are the validation metrics stored inside each checkpoint by Ultralytics at
training time (box precision, recall, mAP at IoU 0.5 and 0.5 to 0.95). They were
measured on each model's own validation split, so they are not directly comparable
between models trained on different data.

| File | Base | Classes | Precision | Recall | mAP50 | mAP50-95 | Notes |
|---|---|---|---|---|---|---|---|
| `model_n.pt` | YOLOv8n | 3 | 0.600 | 0.455 | 0.502 | 0.243 | Default. Fast on CPU. |
| `model_s.pt` | YOLOv8s | 3 | 0.585 | 0.456 | 0.485 | 0.240 | Slower, no better on its validation set. |
| `model_m.pt` | YOLOv8m | 3 | 0.542 | 0.454 | 0.462 | 0.229 | Slowest. Its own class names are `edge-chipping/broken-corner`, `surface-defects`, `line/crack`; CeraFlaw maps them correctly. |
| `model_2dn.pt` | YOLOv8n | **2** | 0.740 | 0.570 | 0.662 | 0.331 | Only edge chipping and surface defects. Never reports line/crack. |
| `withoutbg.pt` | YOLOv8n | **2** | 0.732 | 0.584 | 0.668 | 0.335 | Two classes, trained on images with the background removed. Best on a plain, uniform conveyor background. |

Choose a model with `CERAFLAW_MODEL_PATH`. The class order in `classes.txt` must match
the model's class IDs.

## Intended use

Counting visible surface and edge defects on ceramic tiles moving under a fixed camera
in a controlled, well-lit inspection station, to support (not replace) a human QC
inspector.

## Not intended for

- Final accept/reject decisions without human review.
- Other materials or products, or handheld or moving cameras.
- Measuring defect size, tile dimensions or shade.

## Performance and limits

- Recall is around 0.45 to 0.58: expect roughly half of defects to be missed by any
  single detection. Tracking across frames helps, because a defect seen in any frame
  while crossing the line is counted, but the true per-tile recall has not been measured.
- Precision of 0.54 to 0.74 means false positives happen, especially on patterned or
  marble-look glazes.
- Fine hairline cracks and small pinholes are the hardest cases.
- Lighting changes, glare and camera angle strongly affect results. Use diffuse,
  constant lighting and mount the camera square to the conveyor.
- The training dataset (source, size, class balance, licence) is not recorded in this
  repository. **To be filled in by the model owner.**

## Licensing

CeraFlaw's own code is MIT licensed. Ultralytics YOLOv8 is AGPL-3.0, and so are
weights trained with it unless an Ultralytics Enterprise licence is held. Builds that
bundle Ultralytics or these weights carry AGPL-3.0 obligations regardless of the MIT
licence on CeraFlaw's code. Resolve this before distributing builds widely.

## Retraining

Follow the [dataset plan](dataset-plan.md). In short:

1. Collect and label images per the plan, with a `tile_id` for every image, and check
   them with `scripts/dataset_tools.py validate`, `splits --freeze test.sha256` (then
   `--frozen` on every later run) and `balance --strict`. Use `augment --balance` on train
   for rare classes (see the [dataset card](dataset-card.md)).
2. Train with Ultralytics, for example
   `yolo detect train model=yolo11s.pt data=ceraflaw.yaml epochs=200 imgsz=1024 flipud=0.5`.
3. Pick the threshold on val, then score the new `best.pt` and the current default on the
   **same** frozen test split with `scripts/evaluate_per_tile.py` and `yolo detect val`.
   It ships only if it meets the gate in [ADR 0011](../architecture/adr/0011-per-tile-model-gate.md):
   mAP50 ≥ 0.80 and per-tile recall ≥ 0.95 for each class.
4. Copy the weights to `backend/models/`, update this card's table (with the dataset
   version and threshold), and record the change in `CHANGELOG.md`.
5. Run the backend on `tests/data/sample.mp4` and a real recording to check counts.
6. For phones, export and parity-check per [on-device export](on-device-export.md), with
   `scripts/export_model.py export` and `export_model.py parity`.

## Open items

- Record the dataset: source, number of images per class, train/val/test split
  (procedure in the [dataset plan](dataset-plan.md)).
- Evaluate all models on one shared test set:
  `scripts/benchmark_models.py --dataset DATA --split test` once the frozen split exists.
- Measure per-tile recall (`scripts/evaluate_per_tile.py`) on the frozen split, then on
  recorded line video (CF-1503).
