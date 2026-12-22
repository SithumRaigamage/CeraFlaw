# Dataset collection and labelling plan

How CeraFlaw gets from today's models (mAP50 0.46 to 0.67, recall 0.45 to 0.58, dataset
unrecorded) to a model that meets the release gate below. Owner: ML engineer. Related
stories: CF-1401 to CF-1411 and CF-1502, CF-1503 in the
[2.0 backlog](../product/backlog-v2.md). Decision record:
[ADR 0011](../architecture/adr/0011-per-tile-model-gate.md) (accepted 2026-12-19).

## 1. Release gate

A model can replace the default only when, on the **frozen test split**:

| Metric | Target | Measured with |
|---|---|---|
| mAP50, mean of the three classes | ≥ 0.80 | `yolo detect val` (official), cross-checked by `evaluate_per_tile.py` |
| Per-tile recall, each class, at the shipped `CERAFLAW_CONFIDENCE` | ≥ 0.95 | `evaluate_per_tile.py` |
| Lower bound of the 95% confidence interval of overall per-tile recall | ≥ 0.92 | `evaluate_per_tile.py` (Wilson interval) |
| False reject rate on clean tiles | ≤ 0.05 (guardrail, not a blocker) | `evaluate_per_tile.py` |

Per-tile recall is what the plant feels: a defective tile that gets no detection is a
PASS that should have been REVIEW or FAIL. A tile counts as caught when any detection
at or above the threshold appears on any image of that tile. The class-level figure
requires a detection of the right class.

The confidence interval is why the test set has to be large. With 150 defective tiles
of a class, an observed recall of 0.973 (146/150) has a lower bound of 0.933; with 100
tiles, 0.970 only reaches 0.915.

## 2. Why the current models fall short

- Recall around 0.5 per box. Hairline cracks and pinholes are the main misses.
- The training data is unknown, so we cannot tell whether glazes, lighting or camera
  setups are missing. Each model was scored on its own validation split.
- Resolution. The station resizes frames to 1024x768 and YOLO letterboxes to 640, so a
  600 mm tile spans about 600 px: roughly **1 mm per pixel**. Hairline cracks
  (0.1 to 0.5 mm wide) are below one pixel and survive only as faint contrast. Decided:
  train and evaluate at 1024 px (section 7).
- Glossy glazes reflect the light bars, and glare hides or imitates defects.

## 3. What to collect

### 3.1 Capture units and sources

The unit is the **physical tile**, never the image. Every image carries a `tile_id`, and
all images of a tile go to the same split.

| Source | Share of images | Per tile | Notes |
|---|---:|---|---|
| Station camera on the line | ~70% | 3 frames as the tile crosses the counting line | Same mount, lens and lighting as production |
| Phone Spot-Check (iOS and Android) | ~30% | 2 photos: top-down under room light, and 30° raking light | Covers the mobile Photo Spot-Check path |
| Defect library re-shoots | inside the two above | 4 rotations x 2 lighting setups | Rejected tiles kept by QC, re-shot on the station |

Defects are rare on a healthy line (often 1 to 3% of tiles), so random line capture
alone will not give enough defects. Ask QC to keep rejected tiles in a **defect
library**: at least 400 physical tiles per class, labelled by the QC lead with the
defect class on the back.

### 3.2 Volume targets

| | edge-chipping | surface-defect | line/crack | clean tiles |
|---|---:|---:|---:|---:|
| Train instances (boxes) | ≥ 1,500 | ≥ 1,500 | ≥ 1,500 | 20 to 30% of images |
| Distinct defective tiles in train | ≥ 600 | ≥ 600 | ≥ 600 | |
| Val instances | ≥ 300 | ≥ 300 | ≥ 300 | 20 to 30% of images |
| Test defective tiles | ≥ 150 | ≥ 150 | ≥ 150 | ≥ 300 clean tiles |

Keep the largest class no more than 3x the smallest in train (checked by
`dataset_tools.py balance`). Line/crack is the hardest and rarest class, so plan
for it first.

### 3.3 Coverage matrix

Record these attributes per image in the manifest. Each value of each attribute should
hold at least 10% of each class's instances; `balance` prints the counts.

| Attribute | Values |
|---|---|
| `finish` | matte, satin, glossy, structured |
| `pattern` | plain, speckled, marble-look, wood-look, printed |
| `colour` | light, mid, dark |
| `tile_size` | the sizes the plant runs (for example 300x300, 600x600, 600x1200 mm) |
| `lighting` | standard diffuse, raking, high glare |
| `source` | station, iphone, android |
| `batch`, `capture_date` | production batch and day (used to build the test split) |

### 3.4 Hard negatives

At least a third of clean tiles should be **hard negatives**: marble veining and printed
lines that look like cracks, speckles that look like pinholes, dust, water spots,
fingerprints, stickers, conveyor marks, and the tile's own bevel. These are where the
false rejects come from, and they cost nothing to collect.

## 4. Labelling guide

Tool: self-hosted CVAT or Label Studio (plant images stay on premises), export in YOLO
format with the class order of `backend/models/classes.txt`.

| ID | Class | Label it when | Box |
|---:|---|---|---|
| 0 | `edge-chipping` | Material is missing on the perimeter or a corner, including broken corners and fleabites | The missing region plus 2 to 3 px |
| 1 | `surface-defect` | Pinhole, blister, glaze drop, crawling, spot, pitting, inclusion away from the edge | Each defect; pinholes closer than ~5 mm share one box |
| 2 | `line/crack` | Any linear fracture in body or glaze, including hairlines visible only under raking light | The visible length. Split cracks longer than a third of the tile into segments so boxes stay tight |

Rules:

- A clean tile gets an **empty** `.txt` file, written only after a labeller checked it.
  A missing label file means "not labelled yet" and fails `validate`.
- Label what a QC inspector would reject, not every mark. Unsure cases get
  `review=yes` in the manifest and go to the QC lead; never guess.
- A crack that ends in a chip gets both a `line/crack` and an `edge-chipping` box.
- A defect under 4 px on either side is below resolution: do not box it, set
  `below_resolution=yes` in the manifest, and keep the tile out of the test split.
- Label every image of a multi-view tile, even views where the defect is hard to see.
  Per-tile scoring takes care of views where it is invisible.

Quality checks:

- Two labellers independently label 10% of train and val and **100% of test**.
- Agreement targets: box F1 ≥ 0.85 at IoU 0.5, tile-level agreement ≥ 0.98. To
  measure it, save labeller B's labels with a confidence column of 1.0 and score them
  with `evaluate_per_tile.py --predictions` against labeller A.
- The QC lead settles every disagreement. Track per-labeller agreement weekly.

### Manifest

`manifest.csv` sits at the dataset root, one row per image:

```csv
image,tile_id,source,finish,pattern,colour,tile_size,lighting,batch,capture_date,labeller,reviewed
images/train/T00042_v1.jpg,T00042,station,glossy,marble-look,light,600x600,standard,B2026-11-03,2026-11-03,ann,yes
```

## 5. Splits

- Split by `tile_id`, about 70/15/15 by tile, stratified so each class keeps its share.
- Build **test first**, from production days and batches that are not used anywhere
  else, and freeze it: store it read-only, record its SHA-256 list in the dataset card,
  and never train or tune on it.
- Pick the confidence threshold on **val** with `evaluate_per_tile.py`, then confirm it
  once on test.
- Augment train only, after splitting. `augment_manifest.csv` records each copy's source.
- Version every dataset (for example `ceraflaw-ds-v2.1`) and name the version in the
  model card row of each model trained on it.

## 6. Tooling

All from `backend/` with `PYTHONPATH=.`:

```bash
# 1. Structural checks: unreadable images, missing or malformed labels, tiny or duplicate
#    boxes, orphan labels, and leakage (same image or same tile in two splits).
python scripts/dataset_tools.py validate /data/ceraflaw-ds-v2 --manifest /data/ceraflaw-ds-v2/manifest.csv

# 2. Balance and coverage against section 3 targets; --strict exits 1 when below target.
python scripts/dataset_tools.py balance /data/ceraflaw-ds-v2 --manifest /data/ceraflaw-ds-v2/manifest.csv --strict

# 2b. Split checks by tile (ratios, stratification, every class present) and freeze test.
python scripts/dataset_tools.py splits /data/ceraflaw-ds-v2 --manifest /data/ceraflaw-ds-v2/manifest.csv \
    --freeze /data/ceraflaw-ds-v2/test.sha256

# 3. Synthetic variants of the train split: glare, blur, rotation, flip, brightness and
#    copy-paste of real surface defects and cracks onto clean tiles.
python scripts/dataset_tools.py augment /data/ds/images/train /data/ds/labels/train /data/ds-aug \
    --ops glare,blur,rotate,flip,brightness,copypaste --seed 7
#    or oversample only rare classes: add --balance [--max-copies 4]

# 4. Per-tile gate on the frozen split (or --predictions for saved YOLO txt output).
#    --imgsz is the YOLO inference size, --frame-size the station resize (default 1024x768).
python scripts/evaluate_per_tile.py /data/ceraflaw-ds-v2 --split test --model runs/detect/train/weights/best.pt \
    --imgsz 1024 --manifest /data/ceraflaw-ds-v2/manifest.csv --conf 0.25 --json eval.json --fail-under

# 5. Compare every model in backend/models on the same split.
python scripts/benchmark_models.py --dataset /data/ceraflaw-ds-v2 --split test --manifest /data/ceraflaw-ds-v2/manifest.csv --imgsz 1024
```

Augmentation notes:

- **Glare** adds soft elliptical highlights like light-bar reflections on glossy glaze.
- **Blur** is Gaussian, motion along the conveyor, or defocus.
- **Rotation** is either an exact 90° step or a small angle (default ±10°) with black
  borders, so no unlabelled copy of a defect appears. Small-angle boxes are the enclosing
  box of the rotated corners and grow a little.
- **Copy-paste** cuts real `surface-defect` and `line/crack` crops (with a margin) and
  blends them onto free areas with Poisson blending, so the glaze colour matches. Edge
  chips are left out by default because they only make sense on the tile edge.
- Keep synthetic images to about a third of train, and never in val or test.
- Ultralytics' own training augmentation (mosaic, HSV, flips) still runs on top. Set
  `flipud=0.5`, since tiles have no up or down.

## 7. Training plan

1. **Baseline.** Score all five current weights on the new test split with
   `benchmark_models.py --dataset`. This finally gives comparable numbers.
2. **Resolution (decided 2026-12-19).** Train every candidate at `imgsz=1024` and keep a
   640 run of the same model as the control. Score both with
   `evaluate_per_tile.py --imgsz 1024` and `--imgsz 640` at the station's current
   `--frame-size 1024x768`. If 1024 wins on line/crack per-tile recall, the station gets a
   higher-resolution feed (a camera of at least 5 MP and a configurable inference frame
   size in the backend, backlog CF-1610); score that with a larger `--frame-size` such as
   `2448x2048`. If 1024 does not win, CF-1610 is closed with the comparison.
3. **Model family.** YOLO11s and YOLO26s (CF-1504), 150 to 300 epochs with early
   stopping, starting from COCO weights. Keep the n size for phones if it is within 0.03
   mAP50 of s.
4. **Imbalance.** Oversample images of rare classes using the factors `balance` prints,
   rather than duplicating files by hand.
5. **Threshold.** Pick the highest threshold that keeps per-tile recall ≥ 0.95 on val,
   then check the false reject rate. A missed defect costs more than a REVIEW.
6. **Error loop.** `evaluate_per_tile.py` lists missed tiles. Group them by manifest
   attribute, collect more of what is missing, and repeat.
7. **Active learning** (CF-1410). Run the candidate on unlabelled line footage, queue
   frames with detections between 0.1 and 0.4 confidence, and label those first.

## 8. Phases

| Phase | Output | Exit check |
|---|---|---|
| 0. Gate set | Labelling guide signed off by QC, frozen test split (≥ 150 defective tiles per class, ≥ 300 clean), double-labelled | `validate` has no errors; labeller agreement on target |
| 1. Bulk collection | Defect library re-shoots, line capture, phone captures to the section 3 volumes | `balance --strict` passes |
| 2. Train and iterate | Candidates at 1024 (640 as control), YOLO11 and YOLO26 | `evaluate_per_tile.py --fail-under` passes on test |
| 3. Ship | Model card row, threshold, Core ML and LiteRT exports | [On-device export](on-device-export.md) parity check passes |

## Open questions

- Which tile sizes, glazes and lines are in scope for the first plant?
- Who signs off the labelling guide on the QC side?
