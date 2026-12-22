# CeraFlaw Dataset Card & Model Benchmark

## Classes

Defined in [`backend/models/classes.txt`](../../backend/models/classes.txt):

| ID | Class Name | Description |
|---:|---|---|
| 0 | `edge-chipping` | Chipped or broken edges/corners along the tile perimeter |
| 1 | `surface-defect` | Glaze pinholes, spots, blisters, or surface pitting |
| 2 | `line/crack` | Hairline or structural cracks across the tile face |

## Included Model Weights (`backend/models/`)

Benchmarked with `cd backend && PYTHONPATH=. ../.venv/bin/python scripts/benchmark_models.py`
on the two sample frames in `backend/tests/data/` (resized to `1024x768`, CPU, Apple Silicon
Mac, Ultralytics 8.4.247), re-run on 2026-12-20:

| Model | Size (MB) | Avg Inference (ms) | Detections on samples | Classes | Notes |
|---|---:|---:|---:|---:|---|
| `model_n.pt` | 5.97 | 20.3 | 1 (`line/crack`) | 3 | Default fast YOLOv8n model |
| `model_s.pt` | 21.48 | 33.2 | 0 | 3 | Balanced YOLOv8s model |
| `model_m.pt` | 49.63 | 73.5 | 0 | 3 | Highest capacity YOLOv8m model |
| `model_2dn.pt` | 5.97 | 18.2 | 0 | 2 | 2-class variant (no `line/crack`) |
| `withoutbg.pt` | 5.97 | 17.1 | 0 | 2 | Background-removed 2-class variant |

Findings from this run:

- Speed is within about 10% of the previous run. Use it to compare models with each other,
  not as a phone or station latency figure.
- The two sample frames say nothing about accuracy: four of the five models find nothing on
  them. Accuracy needs the frozen test split
  (`benchmark_models.py --dataset DATA --split test`), which does not exist yet. So the
  mAP50 ≥ 0.80 gate cannot be measured until that split is built.

## Dataset Tooling (`backend/scripts/`)

Run from `backend/` with `PYTHONPATH=.`. The [dataset plan](dataset-plan.md) explains the
targets these tools check against.

| Command | What it does |
|---|---|
| `python scripts/dataset_tools.py validate DATA [--manifest m.csv]` | Unreadable images, missing or malformed labels, out-of-range classes, tiny, duplicate or out-of-frame boxes, orphan labels, and leakage of identical images or the same tile across splits. Exits 1 on errors. |
| `python scripts/dataset_tools.py balance DATA [--manifest m.csv] [--strict]` | Instances and images per class and split, clean-tile ratio, box size buckets, manifest attribute coverage, oversample factors, and the gaps against the plan's targets. `audit` is an alias. |
| `python scripts/dataset_tools.py splits DATA [--manifest m.csv] [--augment-manifest a.csv]` | Checks the split itself, by tile: train/val/test present, no images outside a split folder, no tile in two splits, every class in every split, tile ratios near 70/15/15 and per-class shares within ±5 points of train (stratified). With `--augment-manifest` (or by file name without one), it also catches augmented copies or their sources in val/test. Exits 1 on errors, and on warnings too with `--strict`. |
| `python scripts/dataset_tools.py splits DATA --freeze test.sha256` / `--frozen test.sha256` | Writes the SHA-256 of every test image and label (`sha256sum -c` compatible), or checks that the frozen test split has not changed since. It refuses to freeze a split that has errors. |
| `python scripts/dataset_tools.py augment IMAGES LABELS OUT [--ops ...]` | Synthetic glare, blur, rotation, flip, brightness and copy-paste of real defects onto clean tiles, with labels moved to match and an `augment_manifest.csv`. Train split only. |
| `python scripts/dataset_tools.py augment IMAGES LABELS OUT --balance [--max-copies 4]` | Oversamples rare classes instead of every image. Each image gets `ceil(largest class / rarest class it shows) - 1` variants (repeat-factor sampling), each with a random op, and copy-paste picks rare-class patches more often. Clean tiles and images of only the largest class get none. |
| `python scripts/evaluate_per_tile.py DATA --split test --model best.pt` | Per-class AP50, precision and recall, mAP50, per-tile recall (overall and per class, with a 95% interval), false reject rate, threshold sweep and missed tiles. `--predictions DIR` scores saved YOLO output instead. |
| `python scripts/export_model.py plan best.pt --target coreml\|litert\|onnx --arch yolo26 --precision int8 --imgsz 1024 --version v2.1` | Prints the exact `yolo export` command for iOS (Core ML) or Android (LiteRT), and the parity steps. Needs no Ultralytics. |
| `python scripts/export_model.py export best.pt --target ... --out-dir exports` | Runs the export, refuses if the model's class names do not match `classes.txt`, renames the result to `ceraflaw-det-<version>-<precision>.<ext>` and writes a `.sha256` next to it. |
| `python scripts/export_model.py parity pt.json export.json` | Compares two `evaluate_per_tile.py --json` results against the [on-device export](on-device-export.md) limits: mAP50 drop < 0.01, per-class tile recall ≥ 0.95 with at most one extra missed tile, false reject rate up at most 0.01. Exits 1 on failure. |
| `python scripts/benchmark_models.py [--dataset DATA --split test]` | Speed of every model in `backend/models/`, and with `--dataset` their accuracy on one shared split. |

`balance` also prints **imbalance warnings** for every split, not only train. They cover a
class with no instances, a class more than 3x rarer than the largest (`--max-imbalance`),
and a class whose boxes are mostly small (< 32 px at 640). Each warning comes with a fix:
`augment --balance` for train, more real tiles for val and test (never augment those),
and imgsz 1024 or tiled crops for small boxes.

### Order of use toward mAP50 ≥ 0.80

```bash
cd backend
D=/data/ceraflaw-ds-v2
PYTHONPATH=. python scripts/dataset_tools.py validate $D --manifest $D/manifest.csv
PYTHONPATH=. python scripts/dataset_tools.py splits $D --manifest $D/manifest.csv --freeze $D/test.sha256
PYTHONPATH=. python scripts/dataset_tools.py balance $D --manifest $D/manifest.csv
PYTHONPATH=. python scripts/dataset_tools.py augment $D/images/train $D/labels/train $D-aug --balance --seed 7
PYTHONPATH=. python scripts/dataset_tools.py splits $D --manifest $D/manifest.csv \
    --augment-manifest $D-aug/augment_manifest.csv --frozen $D/test.sha256
# train, then pick the threshold on val and gate once on test:
PYTHONPATH=. python scripts/evaluate_per_tile.py $D --split test --model best.pt --imgsz 1024 \
    --manifest $D/manifest.csv --fail-under
```

Synthetic data supports real data but cannot replace it. Copy-paste does not make
`edge-chipping` (chips only make sense on an edge), so that class still needs real
defect-library tiles. Count only real instances toward the 1,500-per-class target.

## Next-Gen Dataset Roadmap (Target: mAP50 ≥ 0.80, per-tile recall ≥ 0.95)

See the [dataset plan](dataset-plan.md) for the full plan. Headline targets:

1. ≥ 1,500 labelled train instances per class from ≥ 600 distinct tiles, across matte,
   satin, glossy and structured glazes and plain and patterned designs.
2. 20 to 30% clean (defect-free) tiles, a third of them hard negatives.
3. A frozen, tile-grouped, double-labelled test split with ≥ 150 defective tiles per
   class, built before retraining on YOLO11/YOLO26.
