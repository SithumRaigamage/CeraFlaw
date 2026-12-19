# Open datasets and models for more defect types

**Purpose:** Survey of public ceramic-tile defect datasets and models (Roboflow Universe,
Kaggle, Mendeley Data, research sets) that could teach CeraFlaw more defect types, with
their licences and how their classes map to the proposed taxonomy. Input to CF-1413,
CF-1414, CF-1511 and [ADR 0012](../architecture/adr/0012-rf-detr-and-extended-taxonomy.md).

**Status:** Research only (Dec 2026). Nothing here is downloaded or trained yet.

## How to read the licence column

- **Verified**: read on the dataset's own page or licence file.
- **Listed (unverified)**: seen in a search-engine summary of the page. Roboflow Universe
  refuses automated page reads, so these must be checked by a person on the page before
  the data is used.
- **Research only**: the licence forbids or does not grant commercial use. Use only for
  experiments and benchmarks, never in shipped weights.

Every dataset that goes into shipped weights must have a verified licence that allows
commercial use (for example CC BY 4.0, CC0, MIT) and be recorded in
[dataset-card.md](dataset-card.md) with its source, version and attribution.

## Proposed taxonomy (v2)

Eight classes. Today's three stay, with `surface_defect` narrowed to "other surface flaw"
so older data still maps somewhere.

| ID | Key | Label | What it is |
|---|---|---|---|
| 0 | `edge_chipping` | `edge-chipping` | Material missing along an edge |
| 1 | `broken_corner` | `broken-corner` | A corner missing or broken off |
| 2 | `line_crack` | `line/crack` | A crack or hairline running across the body or glaze |
| 3 | `scratch` | `scratch` | A thin surface scratch that does not go through the glaze |
| 4 | `pinhole` | `pinhole` | Small holes or pits in the glaze |
| 5 | `stain` | `stain` | Discoloured spot, dot or colour block on the face |
| 6 | `glaze_defect` | `glaze-defect` | Glaze missing, crawled, cratered or detached |
| 7 | `surface_defect` | `surface-defect` | Any other surface flaw (uneven, scar, thickness) |

Labels must not be substrings of each other (the detector matches by substring), so the
old `surface-defect` label keeps its meaning only for class 7. CF-1402 (labelling guide)
must define each class with examples before relabelling.

## Candidate sources

| # | Source | Classes (as published) | Size | Format | Licence | Use |
|---|---|---|---|---|---|---|
| 1 | Roboflow Universe, `datn-vas6s/ceramic-tile-defects` (v14) | hole, line, edge-chipping | 941 images | YOLO, COCO export | Unknown | High: same domain as today; used in Roboflow's RF-DETR tile tutorial (mAP50 0.672, validation). Verify licence. |
| 2 | GitHub `lonlonago/Tile-Defect-Detection-Dataset-2238-imagesVOC-YOLO-format` | edge-chipping, hole, line | 2,238 images, 3,650 boxes | VOC + YOLO | Unknown (check repo) | High if licence allows; may overlap with #1. Deduplicate. |
| 3 | Roboflow Universe, `ceramic/ceramic-defect-detection` | chip crack, glaze, pin_hole, pinhole, scratch | Small (0 downloads listed) | Roboflow export | Listed (unverified): CC BY 4.0 | Adds pinhole, glaze, scratch. Merge `pin_hole` and `pinhole`. Check quality. |
| 4 | Roboflow Universe, `mokshith-4qgk4/tiles-defect-detection` | crack, crater, glaze detachment, lacunae (+1) | Small | Roboflow export | Listed (unverified): CC BY 4.0 | Adds glaze defects. |
| 5 | Roboflow Universe, `spencerworkspace/ceramic-tile-surface-defects` | crack, scratch, stain, normal, nonCeramic | about 2,687 images | **Classification** (no boxes) | Listed (unverified): CC BY 4.0 | Stain and scratch examples, but no boxes: needs box labelling first, or use as negatives (`normal`). |
| 6 | Mendeley Data, "Ceramic-defect" (DOI 10.17632/55yb7hh55r.1) | adhesion, scar, spot, uneven, abnormal thickness, edge | 2,892 images, about 7,400 boxes | COCO, VOC, YOLO | Unknown (licence field not seen) | High if licence allows. Ceramic **substrates**, not tiles: check domain gap. |
| 7 | Mendeley Data, "ceramics-defects-detection" (47x6jdbr5j) | normal, defective | 1,600 images | Classification | Unknown | Clean-tile negatives (CF-1409). |
| 8 | Alibaba Tianchi 2021 Guangdong tile contest (dataset 110088) | edge, corner, white dot, light colour block, dark colour block, aperture | 5,388 images (4096 to 8192 px) | Contest JSON | Unknown, likely contest terms | Best broken-corner and stain source, but treat as research only until terms are confirmed. |
| 9 | MVTec AD, `tile` category | anomaly masks (crack, oil, glue strip, gray stroke, rough) | Not checked | Masks | Verified: CC BY-NC-SA 4.0 | Research only. Good benchmark for unseen-defect recall. |
| 10 | Magnetic Tile Defects (Huang et al. 2020) | blowhole, break, crack, fray, uneven, free | about 1,344 images | Masks | "Other", research use | Research only. Different material. |
| 11 | Kaggle `ziya07/ceramic-defects-dataset` | Not confirmed | Not confirmed | Not confirmed | Unknown | Check page. |

Kaggle searches found no tile set with box labels for stain, scratch or pinhole; most
tile data is on Roboflow Universe, Mendeley and GitHub.

## Class mapping to the v2 taxonomy

| v2 class | Sources and their class names |
|---|---|
| `edge_chipping` | #1 edge-chipping, #2 edge-chipping, #6 edge, #8 edge, current CeraFlaw data |
| `broken_corner` | #8 corner; split from current `edge-chipping/broken-corner` (model_m data) by relabelling |
| `line_crack` | #1 line, #2 line, #3 chip crack (check), #4 crack, #5 crack (no boxes) |
| `scratch` | #3 scratch, #5 scratch (no boxes) |
| `pinhole` | #1 hole, #2 hole, #3 pin_hole + pinhole, #8 aperture (check) |
| `stain` | #5 stain (no boxes), #6 spot, #8 white dot, light and dark colour block |
| `glaze_defect` | #3 glaze, #4 glaze detachment, crater, lacunae |
| `surface_defect` | #6 adhesion, scar, uneven, abnormal thickness; current `surface-defect` data |

`broken_corner`, `scratch` and `stain` have the least open box data. Plan to label our
own station images for them (CF-1403, CF-1405).

## Models

| Model | Licence | Notes |
|---|---|---|
| RF-DETR Nano / Small / Medium / Large | Verified: Apache 2.0 (`pip install rfdetr`, Python 3.10+) | Recommended base (ADR 0012). Fine-tunes from a COCO checkpoint. Atto, Femto, Pico, XL and 2XL sizes are under the Platform Model License 1.0, not Apache: do not use them. |
| Ultralytics YOLO11 / YOLO26 | AGPL-3.0 | Current family; keep as baseline for CF-1504. |
| Roboflow Universe trained models (#1 to #4) | Per project | Hosted inference sends images to Roboflow's cloud; downloadable weights may need a paid plan. Use their datasets, train our own weights. |

## Next steps

1. A person opens each Roboflow and Mendeley page, records the exact licence, version
   and attribution, and marks rows **Verified** or drops them.
2. `scripts/open_datasets.py` (CF-1413) downloads the verified sets (Roboflow API key in
   `ROBOFLOW_API_KEY`, Kaggle token in `~/.kaggle`), remaps classes with the table above,
   deduplicates by image hash, and writes one YOLO and COCO dataset with a manifest.
3. Train RF-DETR on Colab or Kaggle (CF-1512), benchmark against `model_n.pt` on the
   same frozen split (CF-1502), and ship only through the ADR 0011 gate.

## Sources

- [Roboflow: Ceramic tile defect detection with RF-DETR](https://roboflow.com/blog/ceramic-defect-detection)
- [Roboflow Universe: tile defect detection use case](https://universe.roboflow.com/use-cases/tile-defect-detection)
- [Roboflow Universe: datn-vas6s/ceramic-tile-defects](https://universe.roboflow.com/datn-vas6s/ceramic-tile-defects)
- [Roboflow Universe: ceramic/ceramic-defect-detection](https://universe.roboflow.com/ceramic/ceramic-defect-detection)
- [Roboflow Universe: mokshith-4qgk4/tiles-defect-detection](https://universe.roboflow.com/mokshith-4qgk4/tiles-defect-detection)
- [Roboflow Universe: spencerworkspace/ceramic-tile-surface-defects](https://universe.roboflow.com/spencerworkspace/ceramic-tile-surface-defects)
- [GitHub: lonlonago tile defect dataset (2,238 images)](https://github.com/lonlonago/Tile-Defect-Detection-Dataset-2238-imagesVOC-YOLO-format)
- [Mendeley Data: Ceramic-defect](https://data.mendeley.com/datasets/55yb7hh55r/1)
- [Mendeley Data: ceramics-defects-detection](https://data.mendeley.com/datasets/47x6jdbr5j/1)
- [CTDD-YOLO paper (Tianchi tile data)](https://www.mdpi.com/2079-9292/13/19/3931)
- [MVTec AD](https://www.mvtec.com/company/research/datasets/mvtec-ad)
- [Magnetic tile defects dataset](https://service.tib.eu/ldmservice/dataset/bibtex/magnetic-tile-defects-dataset)
- [Kaggle: ziya07/ceramic-defects-dataset](https://www.kaggle.com/datasets/ziya07/ceramic-defects-dataset/data)
- [RF-DETR licensing](https://roboflow.com/model-licenses/rf-detr)
- [RF-DETR on PyPI](https://pypi.org/project/rfdetr/)
