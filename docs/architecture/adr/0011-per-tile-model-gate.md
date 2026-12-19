# 0011. Per-tile recall on a frozen, tile-grouped test split gates model releases

- Status: Accepted
- Date: 2026-12-19

## Context

The shipped weights report box mAP50 between 0.46 and 0.67, each on its own validation
split, so they cannot be compared. Box metrics also don't say what the plant cares
about: whether a defective tile is flagged at all. One tile can appear in several
images (line frames, phone photos, re-shoots), so random image-level splits leak the
same tile into train and test and make every metric look better than it is.

## Decision

- Every image carries a `tile_id`. Splits are made by tile, and the test split is
  built first from separate production days and batches, then frozen.
- A model ships only if, on that test split, mean mAP50 is at least 0.80 and per-tile
  recall is at least 0.95 for each class at the shipped `CERAFLAW_CONFIDENCE`, with the
  lower bound of the 95% Wilson interval of overall per-tile recall at least 0.92.
- The confidence threshold is chosen on val as the highest value that keeps per-tile
  recall at 0.95, then confirmed once on test.
- Candidates are trained and evaluated at `imgsz=1024`, with a 640 run as the control,
  because hairline cracks are thinner than a pixel at 640. If 1024 wins on line/crack,
  the station moves to a higher-resolution feed (backlog CF-1610).
- `backend/scripts/evaluate_per_tile.py` is the reference implementation, and
  `dataset_tools.py validate` fails on tile or image leakage across splits.

Details are in [the dataset plan](../../ml/dataset-plan.md).

## Consequences

Models become comparable, and the gate matches the operator's view: a missed tile is a
false PASS. The test set must be large (at least 150 defective tiles per class) and
fully double-labelled, which costs labelling time before any training. Favouring recall
raises false rejects, so the clean-tile false reject rate is tracked as a guardrail.
Training at 1024 px costs about 2.5x the compute of 640, and inference is slower on CPU
and phones; the benchmark must show the speed budget still holds.
Exported phone models must pass the same check (see
[on-device export](../../ml/on-device-export.md)).
