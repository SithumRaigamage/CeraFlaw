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

## Dataset Tooling (`backend/scripts/dataset_tools.py`)

- **Audit a YOLO dataset** (class balance, missing labels, clean/negative tile count):
  ```bash
  cd backend && PYTHONPATH=. ../.venv/bin/python scripts/dataset_tools.py audit /path/to/dataset
  ```
- **Generate lighting, blur, and flip augmentations**:
  ```bash
  cd backend && PYTHONPATH=. ../.venv/bin/python scripts/dataset_tools.py augment /path/to/images /path/to/labels /path/to/out
  ```

## Next-Gen Dataset Roadmap (Target: mAP50 ≥ 0.80)

1. Collect ≥ 1,500 labelled instances per class across matte, glossy, and patterned glazes.
2. Include ≥ 20% clean (defect-free) negative tiles to suppress false positives.
3. Freeze a plant-specific test split before retraining on YOLO11/YOLO26.
