# On-device export: Core ML (iOS) and LiteRT (Android)

How to turn an approved CeraFlaw model into files that run offline on phones, for the
mobile Photo Spot-Check (backlog epic 12, story CF-1508). Nothing in the app uses these
files yet. This page is the procedure for when it does.

Checked against the Ultralytics docs in December 2026:
[Core ML export](https://docs.ultralytics.com/integrations/coreml) and
[LiteRT export](https://docs.ultralytics.com/integrations/litert). Export arguments
change between Ultralytics releases, so re-check those pages and pin the version you
export with.

## Before you export

- Export only a model that passed the gate in the [dataset plan](dataset-plan.md), and
  export from that exact `best.pt`.
- Use the same `imgsz` the model was trained at. The plan trains at 1024, so replace
  `imgsz=640` below with `imgsz=1024` for those models. Phones letterbox the photo to that
  size; check speed on a mid-range phone, and keep a 640 export if 1024 is too slow.
- Class order must match `backend/models/classes.txt`
  (`edge-chipping`, `surface-defect`, `line/crack`). Ultralytics writes the class names
  into the exported metadata. Check them after export.
- Prefer **YOLO26** for phones. Its NMS-free head (`nms=False`) gives final boxes
  straight from the model, so the app needs no NMS code. YOLO11 and YOLOv8 still need NMS.

`backend/scripts/export_model.py` wraps the commands below: `plan` prints them, `export`
runs them (class-name check, rename, SHA-256), and `parity` applies the limits in the
parity check. Run it from `backend/` with `PYTHONPATH=.`.

## Licence first

Ultralytics, and weights trained with it, are AGPL-3.0. Bundling a model in a
closed-source iOS or Android app needs an Ultralytics Enterprise licence, or the whole
app must be released under AGPL-3.0. The `ultralytics_yolo` Flutter plugin is dual
licensed the same way. Settle this before any store release (see the model card's
licensing section).

## Core ML (iOS)

Export on macOS or x86-64 Linux, Python 3.13 or older (not Windows or ARM Linux).

```bash
pip install "ultralytics[export-coreml]"

# YOLO26: NMS-free output, 8-bit weights (iOS 16+). This matches Ultralytics' own iOS models.
yolo export model=best.pt format=coreml quantize=8 nms=False imgsz=640

# YOLO11 / YOLOv8: embed NMS so the app gets final boxes (FP16, iOS 15+).
yolo export model=best.pt format=coreml quantize=16 nms=True imgsz=640
```

- The output is `best.mlpackage`, a folder. Rename it right away, keeping the suffix,
  for example `ceraflaw-det-v2.1-int8.mlpackage`. The next export overwrites the name.
- `quantize=8` (8-bit weights, FP16 compute) needs iOS 16 or macOS 13. FP16 and FP32
  run on iOS 15 or macOS 12.
- With `nms=False`, the output is up to `max_det` rows of `x1, y1, x2, y2, score, class`
  in input pixels. Drop rows below the threshold chosen in the plan.
- With `nms=True`, the package is a pipeline with `confidence` and `coordinates`
  outputs, and takes `confidenceThreshold` and `iouThreshold` as inputs. Validate it
  with `conf=0.001`, because boxes below the export `conf` are already gone.
- The input is named `image` and takes RGB 0 to 255 (scaling is built in). Output names
  are generated, so read them from the model description instead of hard-coding them.
- Run it with Vision (`VNCoreMLRequest`, which resizes camera frames for you) or the
  Ultralytics iOS SDK. Allow the CPU and Neural Engine compute units.

## LiteRT (Android)

LiteRT is the new name for TensorFlow Lite. The file is still `.tflite`, and
`format=tflite` now logs a deprecation warning and produces the same LiteRT file.

```bash
pip install "ultralytics[export-litert]"

# YOLO26, FP32, NMS-free output: the safest first build.
yolo export model=best.pt format=litert nms=False imgsz=640

# 8-bit weights, FP32 activations: about 4x smaller, no calibration, NMS-free output kept.
yolo export model=best.pt format=litert quantize=w8a32 nms=False imgsz=640

# Full INT8 (fastest on NPUs and DSPs): calibrate on real CeraFlaw val images, not COCO.
yolo export model=best.pt format=litert quantize=8 data=/data/ceraflaw-ds-v2/ceraflaw.yaml fraction=300 imgsz=640
```

- Files: `best.tflite` (FP32), `best_w8a32.tflite`, `best_int8.tflite`. Rename them with
  the model version.
- `nms=True` is not supported for LiteRT. Ultralytics 8.4.247 does not list `nms` among
  the LiteRT export arguments at all, so `export_model.py` leaves it out. If your version
  rejects `nms=False` in the commands above, drop it. With full INT8 (`quantize=8`), the NMS-free
  branch is turned off, so the app must run NMS itself.
- Input layout changed: LiteRT exports take **NCHW float32 in 0 to 1**, while older
  TFLite exports took NHWC. Check this in any native preprocessing code.
- Requirements at time of writing: Python 3.10+, `litert-torch` 0.11+, `ai-edge-litert`
  2.1.4+, torch 2.4 up to (not including) 2.15.
- Run it with the LiteRT `Interpreter` and the GPU delegate (or NNAPI or QNN for INT8),
  or through the Ultralytics Flutter plugin.

## Parity check (required)

A quantised model can lose small cracks first. Before publishing, score every export on
the **frozen test split** against the source `best.pt`:

```bash
# 1. Predictions from each export (Core ML predict needs macOS).
yolo predict model=ceraflaw-det-v2.1-int8.mlpackage source=/data/ceraflaw-ds-v2/images/test \
    conf=0.001 save_txt=True save_conf=True project=runs/parity name=coreml_int8 exist_ok=True

# 2. Same per-tile scoring as the .pt model (from backend/, PYTHONPATH=.)
python scripts/evaluate_per_tile.py /data/ceraflaw-ds-v2 --split test \
    --predictions runs/parity/coreml_int8/labels --manifest /data/ceraflaw-ds-v2/manifest.csv \
    --conf 0.25 --json parity-coreml-int8.json
```

Run both steps for `best.pt` too, so both models are scored on identical inputs.
`yolo predict` works on the original photo, as a phone does, without the station's
1024x768 resize.

Ship an export only if:

| Check | Limit |
|---|---|
| mAP50 drop vs `best.pt` | < 0.01 (one point, as CF-1508 requires) |
| Per-tile recall, each class | No drop below 0.95, and no more than 1 extra missed tile per class |
| False reject rate | No more than +0.01 |

If INT8 fails, ship FP16 (Core ML) or `w8a32` (LiteRT) instead and note it in the model
card.

## Flutter integration (later)

Two paths, decided when on-device Spot-Check is built:

1. **`ultralytics_yolo` plugin** (version 0.8.x at time of writing, iOS and Android). Put
   the `.tflite` in `android/app/src/main/assets` or `assets/models/`, and the
   `.mlpackage` in the Xcode workspace or `assets/models/` as `.mlpackage.zip`. Then
   `YOLO(modelPath: ..., task: YOLOTask.detect)` for single photos, or `YOLOView` for a
   live camera. AGPL-3.0 unless licensed.
2. **Platform channels** to native Vision (iOS) and the LiteRT Interpreter (Android).
   More code, but no extra licence beyond the model itself.

Either way, the app must apply the same verdict rules as the backend's `inspect_image`
(ADR 0010), so a phone and a station give the same verdict for the same detections.

## Publishing

- Do not commit exported models to Git. Attach them to the GitHub release, or Git LFS
  if they must live in the repo, with a SHA-256 checksum next to each file.
- Name files `ceraflaw-det-<model version>-<precision>.<ext>` and add a row per export
  to the [model card](model-card.md): source weights, dataset version, precision, size,
  parity results and minimum OS version.
