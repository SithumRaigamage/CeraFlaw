"""Flask HTTP API for the CeraFlaw desktop, mobile, and web app."""

from __future__ import annotations

import base64
import csv
import io
import logging
import time
from collections.abc import Iterator
from pathlib import Path

import cv2
import numpy as np
from flask import Flask, Response, jsonify, request
from flask_cors import CORS

from . import __version__
from .config import BACKEND_DIR, Config
from .db import Database
from .detector import DefectCounter, PredictFn, inspect_image, load_classes, yolo_predictor
from .worker import DetectionWorker

log = logging.getLogger(__name__)

MODEL_DESCRIPTIONS: dict[str, str] = {
    "model_n.pt": "YOLOv8n — Fast default model (3 classes)",
    "model_s.pt": "YOLOv8s — Balanced speed & accuracy (3 classes)",
    "model_m.pt": "YOLOv8m — High-accuracy production model (3 classes)",
    "model_2dn.pt": "YOLOv8n 2-class — Edge chipping & surface defect",
    "withoutbg.pt": "YOLOv8n 2-class — Background-removed training",
}


def build_worker(
    config: Config,
    model_path: Path | None = None,
    camera_source: int | str | None = None,
) -> DetectionWorker:
    active_model = model_path or config.model_path
    source = camera_source if camera_source is not None else config.camera_source

    def counter_factory() -> DefectCounter:
        return DefectCounter(
            predict=yolo_predictor(active_model, config.confidence),
            class_names=load_classes(config.classes_path),
            line_x=config.line_x,
            line_offset=config.line_offset,
            frame_size=(config.frame_width, config.frame_height),
        )

    return DetectionWorker(counter_factory, source, config.show_window)


def _decode_image_from_request() -> np.ndarray | None:
    if "image" in request.files:
        raw = request.files["image"].read()
    else:
        body = request.get_json(silent=True) or {}
        b64 = body.get("image_base64")
        if not b64 or not isinstance(b64, str):
            return None
        if "," in b64:
            b64 = b64.split(",", 1)[1]
        try:
            raw = base64.b64decode(b64)
        except Exception:
            return None
    if not raw:
        return None
    buf = np.frombuffer(raw, dtype=np.uint8)
    return cv2.imdecode(buf, cv2.IMREAD_COLOR)


def create_app(
    config: Config | None = None,
    worker: DetectionWorker | None = None,
    db: Database | None = None,
    predictor: PredictFn | None = None,
) -> Flask:
    config = config or Config()
    owns_worker = worker is None
    active_worker = worker or build_worker(config)
    db = db or Database(config.db_path)

    app = Flask(__name__)
    CORS(app)
    state: dict[str, object] = {
        "inspection_id": None,
        "batch_id": None,
        "tile_size": None,
        "model_path": config.model_path,
        "predictor": predictor,
    }

    def error(message: str, status: int):
        return jsonify({"error": message}), status

    def active_model_name() -> str:
        return Path(state["model_path"]).name  # type: ignore[arg-type]

    def get_predictor() -> PredictFn:
        if state["predictor"] is None:
            state["predictor"] = yolo_predictor(
                state["model_path"],  # type: ignore[arg-type]
                config.confidence,
            )
        return state["predictor"]  # type: ignore[return-value]

    def status_payload() -> dict:
        return {
            "running": active_worker.running,
            "batch_id": state["batch_id"],
            "tile_size": state["tile_size"],
            "counts": active_worker.counts,
            "error": active_worker.error,
            "active_model": active_model_name(),
        }

    def start(batch_id: str, tile_size: str, source: str | None = None):
        nonlocal active_worker
        if active_worker.running:
            return error("Detection is already running", 409)
        if owns_worker:
            cam_source: int | str = config.camera_source
            if source == "demo":
                demo_video = BACKEND_DIR / "tests" / "data" / "sample.mp4"
                if demo_video.exists():
                    cam_source = str(demo_video)
            active_worker = build_worker(
                config,
                model_path=state["model_path"],  # type: ignore[arg-type]
                camera_source=cam_source,
            )
        try:
            active_worker.start()
        except Exception as exc:
            log.exception("Could not start detection")
            return error(f"Could not start detection: {exc}", 500)
        state.update(
            inspection_id=db.start_inspection(batch_id, tile_size),
            batch_id=batch_id,
            tile_size=tile_size,
        )
        return jsonify(status_payload()), 201

    def stop():
        if state["inspection_id"] is None and not active_worker.running:
            return error("Detection is not running", 409)
        # the video source may already have ended on its own; still save the run
        counts = active_worker.stop() if active_worker.running else active_worker.counts
        if state["inspection_id"] is not None:
            db.finish_inspection(int(state["inspection_id"]), counts)  # type: ignore[arg-type]
        result = {**status_payload(), "counts": counts}
        state.update(inspection_id=None, batch_id=None, tile_size=None)
        return jsonify(result), 200

    # ---- API v1 ---------------------------------------------------------

    @app.get("/api/health")
    def health():
        return jsonify(
            {
                "status": "ok",
                "version": __version__,
                "active_model": active_model_name(),
            }
        )

    @app.post("/api/detection/start")
    def api_start():
        body = request.get_json(silent=True) or {}
        batch_id = str(body.get("batch_id", "")).strip()
        tile_size = str(body.get("tile_size", "")).strip()
        source = body.get("source")
        if not batch_id or not tile_size:
            return error("batch_id and tile_size are required", 400)
        return start(batch_id, tile_size, str(source) if source else None)

    @app.post("/api/detection/stop")
    def api_stop():
        return stop()

    @app.get("/api/detection/status")
    def api_status():
        return jsonify(status_payload())

    @app.get("/api/detection/stream")
    def api_stream():
        def frames() -> Iterator[bytes]:
            while active_worker.running:
                jpeg = active_worker.latest_jpeg
                if jpeg:
                    yield b"--frame\r\nContent-Type: image/jpeg\r\n\r\n" + jpeg + b"\r\n"
                time.sleep(0.05)

        return Response(frames(), mimetype="multipart/x-mixed-replace; boundary=frame")

    @app.get("/api/detection/frame")
    def api_frame():
        jpeg = active_worker.latest_jpeg
        if jpeg is None:
            return error("No frame available yet", 404)
        return Response(jpeg, mimetype="image/jpeg", headers={"Cache-Control": "no-store"})

    @app.post("/api/inspect/image")
    def api_inspect_image():
        frame = _decode_image_from_request()
        if frame is None:
            return error("A valid image file or image_base64 payload is required", 400)

        body = request.get_json(silent=True) or {}
        batch_id = str(
            request.form.get("batch_id") or body.get("batch_id") or "SPOT-CHECK"
        ).strip()
        tile_size = str(
            request.form.get("tile_size") or body.get("tile_size") or "60x60"
        ).strip()
        save_raw = request.form.get("save") if request.files else body.get("save", True)
        should_save = str(save_raw).lower() not in {"false", "0", "no"}

        t0 = time.perf_counter()
        try:
            class_names = load_classes(config.classes_path)
            annotated, report = inspect_image(
                frame,
                get_predictor(),
                class_names,
                frame_size=(config.frame_width, config.frame_height),
            )
        except Exception as exc:
            log.exception("Spot-check inspection failed")
            return error(f"Inspection failed: {exc}", 500)

        elapsed_ms = round((time.perf_counter() - t0) * 1000, 1)
        ok, buf = cv2.imencode(".jpg", annotated, [cv2.IMWRITE_JPEG_QUALITY, 90])
        if not ok:
            return error("Could not encode annotated image", 500)

        inspection_id = None
        if should_save:
            inspection_id = db.record_spot_check(
                batch_id, tile_size, report["counts"], report["verdict"]
            )

        return jsonify(
            {
                **report,
                "batch_id": batch_id,
                "tile_size": tile_size,
                "inspection_id": inspection_id,
                "model": active_model_name(),
                "inference_ms": elapsed_ms,
                "annotated_image_base64": base64.b64encode(buf.tobytes()).decode("ascii"),
            }
        )

    @app.get("/api/models")
    def api_models():
        models_dir = Path(state["model_path"]).parent  # type: ignore[arg-type]
        current = active_model_name()
        items = []
        if models_dir.exists():
            for path in sorted(models_dir.glob("*.pt")):
                items.append(
                    {
                        "name": path.name,
                        "size_mb": round(path.stat().st_size / (1024 * 1024), 2),
                        "active": path.name == current,
                        "description": MODEL_DESCRIPTIONS.get(path.name, "Custom YOLO weights"),
                    }
                )
        return jsonify({"active_model": current, "models": items})

    @app.post("/api/models/select")
    def api_select_model():
        if active_worker.running:
            return error("Cannot switch model while detection is running", 409)
        body = request.get_json(silent=True) or {}
        name = str(body.get("model", "")).strip()
        if not name:
            return error("model is required", 400)
        models_dir = Path(state["model_path"]).parent  # type: ignore[arg-type]
        candidate = (models_dir / name).resolve()
        if candidate.parent != models_dir.resolve() or not candidate.is_file():
            return error(f"Model '{name}' not found", 404)
        state["model_path"] = candidate
        if predictor is None:
            state["predictor"] = None
        return jsonify({"active_model": candidate.name})

    @app.get("/api/analytics/summary")
    def api_analytics_summary():
        return jsonify(db.summary())

    @app.get("/api/history")
    def api_history():
        return jsonify(db.list_inspections())

    @app.get("/api/history/export")
    def api_history_export():
        rows = db.list_inspections()
        buf = io.StringIO()
        writer = csv.writer(buf)
        writer.writerow(
            [
                "id",
                "batch_id",
                "tile_size",
                "source_type",
                "verdict",
                "started_at",
                "ended_at",
                "edge_chipping_count",
                "surface_defect_count",
                "line_crack_count",
                "total_defects",
            ]
        )
        for r in rows:
            total = (
                r["edge_chipping_count"]
                + r["surface_defect_count"]
                + r["line_crack_count"]
            )
            writer.writerow(
                [
                    r["id"],
                    r["batch_id"],
                    r["tile_size"],
                    r.get("source_type", "line"),
                    r.get("verdict", "PASS"),
                    r["started_at"],
                    r.get("ended_at") or "",
                    r["edge_chipping_count"],
                    r["surface_defect_count"],
                    r["line_crack_count"],
                    total,
                ]
            )
        return Response(
            buf.getvalue(),
            mimetype="text/csv",
            headers={"Content-Disposition": "attachment; filename=ceraflaw-history.csv"},
        )

    @app.delete("/api/history")
    def api_clear_history():
        db.clear()
        return "", 204

    # ---- Legacy routes used by app versions before 1.0 --------------------

    @app.route("/", methods=["GET", "POST"])
    def legacy_root():
        if request.method == "POST" and request.form.get("start"):
            batch_id = request.form.get("batch_id", "unknown")
            tile_size = request.form.get("tile_size", "unknown")
            response, status = start(batch_id, tile_size)
            return response, 200 if status == 201 else status
        if request.method == "GET" and request.args.get("stop"):
            return stop()
        return error("Invalid request", 400)

    @app.get("/get_counts")
    def legacy_counts():
        return jsonify(active_worker.counts)

    return app
