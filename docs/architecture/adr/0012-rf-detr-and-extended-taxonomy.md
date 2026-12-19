# 0012. RF-DETR detector and an extended defect taxonomy

- Status: Proposed
- Date: 2026-12-19

## Context

CeraFlaw detects three defect types (edge chipping, surface defect, line/crack) with
YOLOv8 weights whose best 3-class mAP50 is 0.50, far below the 0.80 gate in
[ADR 0011](0011-per-tile-model-gate.md). Operators also need stains, scratches, pinholes
and broken corners called out separately, not lumped into "surface defect" or "edge
chipping".

Public tile datasets on Roboflow Universe, Mendeley and GitHub cover most of these types
(see [open datasets](../../ml/open-datasets.md)). Roboflow's RF-DETR, fine-tuned on a
941-image tile set with our three classes, reached mAP50 0.672 on validation, ahead of
our YOLOv8 weights. RF-DETR Nano to Large are Apache 2.0, while Ultralytics YOLO and
weights trained with it are AGPL-3.0, which constrains distribution.

Each defect type is also a fixed column in SQLite (`<key>_count`), in the API `Counts`
schema and in the app's `DefectCounts`. Adding five types that way means five columns
now and more for every future class.

## Decision

1. **Taxonomy v2** with eight classes: `edge_chipping`, `broken_corner`, `line_crack`,
   `scratch`, `pinhole`, `stain`, `glaze_defect`, `surface_defect` (other surface
   flaws). Definitions and the mapping from public datasets live in
   [open datasets](../../ml/open-datasets.md) and the CF-1402 labelling guide.
2. **RF-DETR as the next detector family.** Add an `rfdetr_predictor` next to
   `yolo_predictor` in `detector.py`, behind the same `predict(frame) -> boxes`
   interface, chosen by the weights file type. Use only the Apache 2.0 sizes (Nano,
   Small, Medium). YOLO stays as the baseline in benchmarks (CF-1504).
3. **Counts become data, not columns.** Store per-class counts in a JSON `defect_counts`
   column keyed by class key, and serve them as a `defect_counts` object in the API. Keep
   the three legacy `*_count` columns and fields filled until 2.0 so pre-2.0 clients keep
   working. The app renders whatever classes the backend reports, using the colour and
   marker of a known key or a neutral fallback.
4. **Training happens off the station.** Use Colab or Kaggle notebooks for GPU training,
   and this Mac (PyTorch MPS) for small runs. Station and phone builds only run inference.
5. **Same release gate.** New weights ship only when they pass ADR 0011 on the frozen
   test split for every class, including the new ones.

## Consequences

- Easier: adding a class later needs a model and labels, not a schema migration, API
  change and app release.
- Easier: Apache 2.0 weights remove the AGPL obligation for builds that use RF-DETR only.
- Harder: a second inference backend to install, test and benchmark; RF-DETR needs
  Python 3.10+ and PyTorch, and CPU speed must be measured before it becomes a default.
- Harder: the colour-blind safe palette (design system) has three distinct hue and shape
  pairs today. Eight classes need eight distinguishable marker shapes plus labels, not
  more hues alone.
- Risk: public datasets differ in camera, lighting and labelling style. Mixed data can
  lower accuracy on our line; the frozen test split must stay our own station images.
- Risk: some public licences are unverified or research only. Only verified,
  commercial-use datasets may go into shipped weights.
