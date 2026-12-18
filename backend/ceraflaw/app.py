"""Flask HTTP API for the CeraFlaw desktop app."""

from __future__ import annotations

import logging
import time
from collections.abc import Iterator

from flask import Flask, Response, jsonify, request
from flask_cors import CORS

from . import __version__
from .config import Config
from .db import Database
from .detector import DefectCounter, load_classes, yolo_predictor
from .worker import DetectionWorker

log = logging.getLogger(__name__)


def build_worker(config: Config) -> DetectionWorker:
    def counter_factory() -> DefectCounter:
        return DefectCounter(
            predict=yolo_predictor(config.model_path, config.confidence),
            class_names=load_classes(config.classes_path),
            line_x=config.line_x,
            line_offset=config.line_offset,
            frame_size=(config.frame_width, config.frame_height),
        )

    return DetectionWorker(counter_factory, config.camera_source, config.show_window)


def create_app(
    config: Config | None = None,
    worker: DetectionWorker | None = None,
    db: Database | None = None,
) -> Flask:
    config = config or Config()
    worker = worker or build_worker(config)
    db = db or Database(config.db_path)

    app = Flask(__name__)
    CORS(app)
    state: dict[str, object] = {"inspection_id": None, "batch_id": None, "tile_size": None}

    def error(message: str, status: int):
        return jsonify({"error": message}), status

    def status_payload() -> dict:
        return {
            "running": worker.running,
            "batch_id": state["batch_id"],
            "tile_size": state["tile_size"],
            "counts": worker.counts,
            "error": worker.error,
        }

    def start(batch_id: str, tile_size: str):
        if worker.running:
            return error("Detection is already running", 409)
        try:
            worker.start()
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
        if state["inspection_id"] is None and not worker.running:
            return error("Detection is not running", 409)
        # the video source may already have ended on its own; still save the run
        counts = worker.stop() if worker.running else worker.counts
        if state["inspection_id"] is not None:
            db.finish_inspection(int(state["inspection_id"]), counts)  # type: ignore[arg-type]
        result = {**status_payload(), "counts": counts}
        state.update(inspection_id=None, batch_id=None, tile_size=None)
        return jsonify(result), 200

    # ---- API v1 ---------------------------------------------------------

    @app.get("/api/health")
    def health():
        return jsonify({"status": "ok", "version": __version__})

    @app.post("/api/detection/start")
    def api_start():
        body = request.get_json(silent=True) or {}
        batch_id = str(body.get("batch_id", "")).strip()
        tile_size = str(body.get("tile_size", "")).strip()
        if not batch_id or not tile_size:
            return error("batch_id and tile_size are required", 400)
        return start(batch_id, tile_size)

    @app.post("/api/detection/stop")
    def api_stop():
        return stop()

    @app.get("/api/detection/status")
    def api_status():
        return jsonify(status_payload())

    @app.get("/api/detection/stream")
    def api_stream():
        def frames() -> Iterator[bytes]:
            while worker.running:
                jpeg = worker.latest_jpeg
                if jpeg:
                    yield b"--frame\r\nContent-Type: image/jpeg\r\n\r\n" + jpeg + b"\r\n"
                time.sleep(0.05)

        return Response(frames(), mimetype="multipart/x-mixed-replace; boundary=frame")

    @app.get("/api/detection/frame")
    def api_frame():
        jpeg = worker.latest_jpeg
        if jpeg is None:
            return error("No frame available yet", 404)
        return Response(jpeg, mimetype="image/jpeg", headers={"Cache-Control": "no-store"})

    @app.get("/api/history")
    def api_history():
        return jsonify(db.list_inspections())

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
        return jsonify(worker.counts)

    return app
