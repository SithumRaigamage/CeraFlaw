---
name: benchmark-model
description: Benchmark CeraFlaw YOLO weights (YOLOv8, YOLO11, YOLO26) on one shared validation set and decide whether a new model can replace the default. Use when training, comparing, upgrading or swapping a detection model, or when asked about mAP, accuracy or speed.
---

# Benchmark a detection model

The release gate for a new default model is **mAP50 >= 0.80 on the shared validation
set**, with recall no lower than the current default. Numbers stored inside each `.pt`
were measured on different splits (see `docs/ml/model-card.md`), so never compare those;
always re-measure on the same data.

1. **Find the inputs.** Ask for, or locate, the dataset YAML (Ultralytics format, class
   order matching `backend/models/classes.txt`) and the candidate weights. Never edit or
   re-save files in `backend/models/`; put new weights there only as new files, and check
   `git lfs` tracks them. If a `.pt` is ~130 bytes it is an LFS pointer: `git lfs pull`.
2. **Environment.** From `backend/`, use `.venv` if present. Ultralytics must be new
   enough for the architecture (YOLO11 needs `ultralytics>=8.3`). Check the pin in
   `requirements.txt` before upgrading it, and record any bump in
   `docs/architecture/tech-stack.md`.
3. **Measure every candidate and the current default** with the same settings:

   ```bash
   python - <<'PY'
   from ultralytics import YOLO
   for w in ["models/model_n.pt", "path/to/candidate.pt"]:
       m = YOLO(w).val(data="path/to/data.yaml", imgsz=640, batch=16, conf=0.001,
                       iou=0.6, split="val", plots=False, verbose=False)
       print(w, f"P={m.box.mp:.3f} R={m.box.mr:.3f} mAP50={m.box.map50:.3f} "
                f"mAP50-95={m.box.map:.3f} speed_ms={m.speed['inference']:.1f}")
       for i, name in m.names.items():
           print("   ", name, f"AP50={m.box.ap50[i]:.3f}")
   PY
   ```

   If a `backend/scripts/benchmark*.py` exists, use it instead so results are reproducible.
4. **Speed on the target hardware.** Report inference ms per frame on CPU (and GPU or
   Apple MPS if available) at the 1024x768 frame size CeraFlaw feeds the model. Live Line
   Station needs a sustained frame rate; flag any candidate slower than the default.
5. **Check it works in the app**: run `python -m pytest` and a sample-clip run
   (`CERAFLAW_CAMERA=tests/data/sample.mp4 CERAFLAW_MODEL_PATH=<weights> python -m ceraflaw`)
   to confirm class names map through `DEFECT_TYPES` and counts rise.
6. **Record results** in `docs/ml/model-card.md` (new row with base, classes, P, R,
   mAP50, mAP50-95, speed, dataset version, date). Changing the default model also means
   updating `Config`, `backend/.env.example`, `docs/operations/configuration.md`, an ADR
   and `CHANGELOG.md`.
7. **Report** a table of all candidates against the gate, per-class AP50 (line/crack is
   usually weakest), and a clear pass/fail recommendation. Don't round numbers up, and
   say which split and dataset version you used.
