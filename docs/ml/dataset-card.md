# CeraFlaw Dataset Card & Model Benchmark

## Classes

Defined in [`backend/models/classes.txt`](../../backend/models/classes.txt):

| ID | Class Name | Description |
|---:|---|---|
| 0 | `edge-chipping` | Chipped or broken edges/corners along the tile perimeter |
| 1 | `surface-defect` | Glaze pinholes, spots, blisters, or surface pitting |
| 2 | `line/crack` | Hairline or structural cracks across the tile face |

## Included Model Weights (`backend/models/`)

Benchmarked via `python scripts/benchmark_models.py` on the sample test frames (`1024x768`):

| Model | Size (MB) | Avg Inference (ms) | Classes | Notes |
|---|---:|---:|---:|---|
| `model_n.pt` | 5.97 | 16.9 | 3 | Default fast YOLOv8n model |
| `model_s.pt` | 21.48 | 32.7 | 3 | Balanced YOLOv8s model |
| `model_m.pt` | 49.63 | 70.3 | 3 | Highest capacity YOLOv8m model |
| `model_2dn.pt` | 5.97 | 16.5 | 2 | 2-class variant (no `line/crack`) |
| `withoutbg.pt` | 5.97 | 16.3 | 2 | Background-removed 2-class variant |

## Dataset Tooling (`backend/scripts/`)

Run from `backend/` with `PYTHONPATH=.`. The [dataset plan](dataset-plan.md) explains the
targets these tools check against.

| Command | What it does |
|---|---|
| `python scripts/dataset_tools.py validate DATA [--manifest m.csv]` | Unreadable images, missing or malformed labels, out-of-range classes, tiny, duplicate or out-of-frame boxes, orphan labels, and leakage of identical images or the same tile across splits. Exits 1 on errors. |
| `python scripts/dataset_tools.py balance DATA [--manifest m.csv] [--strict]` | Instances and images per class and split, clean-tile ratio, box size buckets, manifest attribute coverage, oversample factors, and the gaps against the plan's targets. `audit` is an alias. |
| `python scripts/dataset_tools.py augment IMAGES LABELS OUT [--ops ...]` | Synthetic glare, blur, rotation, flip, brightness and copy-paste of real defects onto clean tiles, with labels moved to match and an `augment_manifest.csv`. Train split only. |
| `python scripts/evaluate_per_tile.py DATA --split test --model best.pt` | Per-class AP50, precision and recall, mAP50, per-tile recall (overall and per class, with a 95% interval), false reject rate, threshold sweep and missed tiles. `--predictions DIR` scores saved YOLO output instead. |
| `python scripts/benchmark_models.py [--dataset DATA --split test]` | Speed of every model in `backend/models/`, and with `--dataset` their accuracy on one shared split. |

## Next-Gen Dataset Roadmap (Target: mAP50 ≥ 0.80, per-tile recall ≥ 0.95)

See the [dataset plan](dataset-plan.md) for the full plan. Headline targets:

1. ≥ 1,500 labelled train instances per class from ≥ 600 distinct tiles, across matte,
   satin, glossy and structured glazes and plain and patterned designs.
2. 20 to 30% clean (defect-free) tiles, a third of them hard negatives.
3. A frozen, tile-grouped, double-labelled test split with ≥ 150 defective tiles per
   class, built before retraining on YOLO11/YOLO26.
