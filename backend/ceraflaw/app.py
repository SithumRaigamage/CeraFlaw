"""Flask HTTP API for the CeraFlaw desktop, mobile, and web app."""

from __future__ import annotations

import base64
import csv
import hashlib
import io
import logging
import threading
import time
from collections.abc import Iterator
from pathlib import Path

import cv2
import numpy as np
from flask import Flask, Response, jsonify, request
from flask_cors import CORS
from werkzeug.exceptions import HTTPException

from . import __version__
from .config import BACKEND_DIR, Config
from .db import STATUSES, Database
from .detector import DefectCounter, PredictFn, inspect_image, load_classes, yolo_predictor
from .verdict import (
    FAIL,
    INCOMPLETE,
    PASS,
    RULE_VERSION,
    VERDICTS,
    Thresholds,
    line_run_verdict,
)
from .worker import DetectionWorker

log = logging.getLogger(__name__)

MODEL_DESCRIPTIONS: dict[str, str] = {
    "model_n.pt": "YOLOv8n — Fast default model (3 classes)",
    "model_s.pt": "YOLOv8s — Balanced speed & accuracy (3 classes)",
    "model_m.pt": "YOLOv8m — High-accuracy production model (3 classes)",
    "model_2dn.pt": "YOLOv8n 2-class — Edge chipping & surface defect",
    "withoutbg.pt": "YOLOv8n 2-class — Background-removed training",
}


THRESHOLDS_KEY = "thresholds"
MAX_PAGE = 1000

_sha_cache: dict[tuple[str, int, int], str] = {}
_sha_lock = threading.Lock()


def model_sha256(path: Path | str) -> str | None:
    """SHA-256 of a weights file, cached by path, size and mtime (files are large)."""
    try:
        stat = Path(path).stat()
    except OSError:
        return None
    key = (str(path), stat.st_size, stat.st_mtime_ns)
    with _sha_lock:
        if key not in _sha_cache:
            digest = hashlib.sha256()
            with open(path, "rb") as fh:
                for chunk in iter(lambda: fh.read(1 << 20), b""):
                    digest.update(chunk)
            _sha_cache[key] = digest.hexdigest()
        return _sha_cache[key]


def config_thresholds(config: Config) -> Thresholds:
    return Thresholds(
        detection=config.confidence,
        review=config.review_conf,
        fail=config.fail_conf,
        crack_always_fails=config.crack_always_fails,
        run_fail_defects=config.run_fail_defects,
    ).validate()


class ThresholdStore:
    """Current verdict thresholds, shared by API threads and the detection thread."""

    def __init__(self, value: Thresholds) -> None:
        self._lock = threading.Lock()
        self._value = value

    def get(self) -> Thresholds:
        with self._lock:
            return self._value

    def set(self, value: Thresholds) -> None:
        with self._lock:
            self._value = value


def build_worker(
    config: Config,
    model_path: Path | None = None,
    camera_source: int | str | None = None,
    thresholds: ThresholdStore | None = None,
) -> DetectionWorker:
    active_model = model_path or config.model_path
    source = camera_source if camera_source is not None else config.camera_source
    store = thresholds or ThresholdStore(config_thresholds(config))

    def detection_conf() -> float:
        return store.get().detection

    def counter_factory() -> DefectCounter:
        return DefectCounter(
            predict=yolo_predictor(active_model, detection_conf),
            class_names=load_classes(config.classes_path),
            line_x=config.line_x,
            line_offset=config.line_offset,
            frame_size=(config.frame_width, config.frame_height),
            min_confidence=detection_conf,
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
    db = db or Database(config.db_path)
    if db.recovered_runs:
        log.warning("Marked %d interrupted run(s) as INCOMPLETE", db.recovered_runs)

    thresholds = ThresholdStore(config_thresholds(config))
    saved = db.get_setting(THRESHOLDS_KEY)
    if saved:
        try:
            thresholds.set(thresholds.get().updated(saved))
        except (TypeError, ValueError):
            log.warning("Ignoring invalid saved thresholds %r", saved)

    owns_worker = worker is None
    active_worker = worker or build_worker(config, thresholds=thresholds)

    app = Flask(__name__)
    app.config["MAX_CONTENT_LENGTH"] = config.max_upload_mb * 1024 * 1024
    CORS(app)
    state: dict[str, object] = {
        "inspection_id": None,
        "batch_id": None,
        "tile_size": None,
        "model_path": config.model_path,
        "predictor": predictor,
        "class_names": None,
    }
    # start/stop/model switch/threshold changes must not interleave (Waitress runs
    # requests on several threads); inference shares one model, which is not
    # thread-safe, so spot-checks are serialised too
    run_lock = threading.RLock()
    predict_lock = threading.Lock()

    def error(message: str, status: int):
        return jsonify({"error": message}), status

    @app.errorhandler(HTTPException)
    def http_error(exc: HTTPException):
        if exc.code == 413:
            return error(f"Upload is larger than {config.max_upload_mb} MB", 413)
        return error(exc.description or exc.name, exc.code or 500)

    @app.errorhandler(Exception)
    def unhandled_error(exc: Exception):
        log.exception("Unhandled error on %s %s", request.method, request.path)
        return error("Internal server error", 500)

    def active_model_name() -> str:
        return Path(state["model_path"]).name  # type: ignore[arg-type]

    def class_names() -> list[str]:
        if state["class_names"] is None:
            state["class_names"] = load_classes(config.classes_path)
        return state["class_names"]  # type: ignore[return-value]

    def get_predictor() -> PredictFn:
        # caller holds predict_lock, so the model is loaded once
        if state["predictor"] is None:
            state["predictor"] = yolo_predictor(
                state["model_path"],  # type: ignore[arg-type]
                lambda: thresholds.get().detection,
            )
        return state["predictor"]  # type: ignore[return-value]

    def provenance() -> dict:
        th = thresholds.get()
        return {
            "rule_version": RULE_VERSION,
            "detection_conf": th.detection,
            "review_conf": th.review,
            "fail_conf": th.fail,
            "model_name": active_model_name(),
            "model_sha256": model_sha256(state["model_path"]),  # type: ignore[arg-type]
        }

    def live_verdict() -> str | None:
        if state["inspection_id"] is None:
            return None
        crack_confs = getattr(active_worker, "crack_confidences", [])
        return line_run_verdict(active_worker.counts, thresholds.get(), crack_confs)

    def status_payload() -> dict:
        verdict = live_verdict()
        return {
            "running": active_worker.running,
            "inspection_id": state["inspection_id"],
            "batch_id": state["batch_id"],
            "tile_size": state["tile_size"],
            "counts": active_worker.counts,
            "error": active_worker.error,
            "active_model": active_model_name(),
            "live_verdict": verdict,
            "alert": verdict == FAIL,
            "run_fail_defects": thresholds.get().run_fail_defects,
        }

    def start(batch_id: str, tile_size: str, source: str | None = None):
        nonlocal active_worker
        with run_lock:
            if active_worker.running or state["inspection_id"] is not None:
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
                    thresholds=thresholds,
                )
            try:
                active_worker.start()
            except Exception as exc:
                log.exception("Could not start detection")
                return error(f"Could not start detection: {exc}", 500)
            inspection_id = db.start_inspection(batch_id, tile_size, provenance=provenance())
            if hasattr(active_worker, "on_progress"):
                active_worker.on_progress = lambda counts: db.checkpoint(inspection_id, counts)
            state.update(inspection_id=inspection_id, batch_id=batch_id, tile_size=tile_size)
            return jsonify(status_payload()), 201

    def stop():
        with run_lock:
            if state["inspection_id"] is None and not active_worker.running:
                return error("Detection is not running", 409)
            # the video source may already have ended on its own; still save the run
            counts = active_worker.stop() if active_worker.running else active_worker.counts
            verdict = live_verdict()
            failed = active_worker.error is not None
            if state["inspection_id"] is not None:
                # a run cut short by a camera or model error has no verdict (rule V12)
                db.finish_inspection(
                    int(state["inspection_id"]),  # type: ignore[arg-type]
                    counts,
                    verdict,
                    incomplete=failed,
                )
            result = {
                **status_payload(),
                "counts": counts,
                "verdict": INCOMPLETE if failed else verdict,
            }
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
            # send each frame once; an idle loop must not re-send the same JPEG
            last_id = -1
            while active_worker.running:
                frame_id = getattr(active_worker, "frame_id", None)
                jpeg = active_worker.latest_jpeg
                if jpeg and frame_id != last_id:
                    last_id = frame_id if frame_id is not None else last_id
                    yield b"--frame\r\nContent-Type: image/jpeg\r\n\r\n" + jpeg + b"\r\n"
                time.sleep(0.03)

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
        batch_id = str(request.form.get("batch_id") or body.get("batch_id") or "SPOT-CHECK").strip()
        tile_size = str(request.form.get("tile_size") or body.get("tile_size") or "60x60").strip()
        save_raw = request.form.get("save") if request.files else body.get("save", True)
        should_save = str(save_raw).lower() not in {"false", "0", "no"}

        th = thresholds.get()
        t0 = time.perf_counter()
        try:
            with predict_lock:
                annotated, report = inspect_image(
                    frame,
                    get_predictor(),
                    class_names(),
                    frame_size=(config.frame_width, config.frame_height),
                    thresholds=th,
                )
        except Exception as exc:
            log.exception("Spot-check inspection failed")
            return error(f"Inspection failed: {exc}", 500)

        elapsed_ms = round((time.perf_counter() - t0) * 1000, 1)
        ok, buf = cv2.imencode(".jpg", annotated, [cv2.IMWRITE_JPEG_QUALITY, 90])
        if not ok:
            return error("Could not encode annotated image", 500)

        record_provenance = provenance()
        inspection_id = None
        if should_save:
            inspection_id = db.record_spot_check(
                batch_id,
                tile_size,
                report["counts"],
                report["verdict"],
                provenance=record_provenance,
            )

        return jsonify(
            {
                **report,
                "ai_verdict": report["verdict"],
                "rule_version": RULE_VERSION,
                "thresholds": th.as_dict(),
                "model_sha256": record_provenance["model_sha256"],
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
        body = request.get_json(silent=True) or {}
        name = str(body.get("model", "")).strip()
        if not name:
            return error("model is required", 400)
        with run_lock:
            if active_worker.running:
                return error("Cannot switch model while detection is running", 409)
            models_dir = Path(state["model_path"]).parent  # type: ignore[arg-type]
            candidate = (models_dir / name).resolve()
            if candidate.parent != models_dir.resolve() or not candidate.is_file():
                return error(f"Model '{name}' not found", 404)
            with predict_lock:
                state["model_path"] = candidate
                if predictor is None:
                    state["predictor"] = None
        return jsonify({"active_model": candidate.name})

    def thresholds_payload() -> dict:
        return {**thresholds.get().as_dict(), "customised": bool(db.get_setting(THRESHOLDS_KEY))}

    @app.get("/api/settings/thresholds")
    def api_get_thresholds():
        return jsonify(thresholds_payload())

    @app.put("/api/settings/thresholds")
    def api_put_thresholds():
        body = request.get_json(silent=True)
        if not isinstance(body, dict) or not body:
            return error("A JSON object with at least one setting is required", 400)
        body.pop("rule_version", None)
        body.pop("customised", None)
        with run_lock:
            if active_worker.running or state["inspection_id"] is not None:
                return error("Cannot change thresholds while detection is running", 409)
            try:
                updated = thresholds.get().updated(body)
            except ValueError as exc:
                return error(str(exc), 400)
            thresholds.set(updated)
            saved = db.get_setting(THRESHOLDS_KEY) or {}
            db.set_setting(THRESHOLDS_KEY, {**saved, **body})
        log.info("Thresholds changed to %s", updated)
        return jsonify(thresholds_payload())

    @app.delete("/api/settings/thresholds")
    def api_reset_thresholds():
        with run_lock:
            if active_worker.running or state["inspection_id"] is not None:
                return error("Cannot change thresholds while detection is running", 409)
            db.delete_setting(THRESHOLDS_KEY)
            thresholds.set(config_thresholds(config))
        return jsonify(thresholds_payload())

    @app.get("/api/analytics/summary")
    def api_analytics_summary():
        return jsonify(db.summary())

    def int_arg(name: str, default: int, low: int, high: int) -> int:
        raw = request.args.get(name)
        if raw is None:
            return default
        try:
            value = int(raw)
        except ValueError:
            raise ValueError(f"{name} must be an integer") from None
        if not low <= value <= high:
            raise ValueError(f"{name} must be between {low} and {high}")
        return value

    @app.get("/api/history")
    def api_history():
        verdict = request.args.get("verdict") or None
        status = request.args.get("status") or None
        if verdict and verdict not in (*VERDICTS, INCOMPLETE):
            return error("verdict must be PASS, REVIEW, FAIL or INCOMPLETE", 400)
        if status and status not in STATUSES:
            return error(f"status must be one of {', '.join(STATUSES)}", 400)
        try:
            limit = int_arg("limit", 500, 1, MAX_PAGE)
            offset = int_arg("offset", 0, 0, 2**31)
        except ValueError as exc:
            return error(str(exc), 400)
        return jsonify(
            db.list_inspections(
                limit=limit,
                offset=offset,
                verdict=verdict,
                status=status,
                batch_id=(request.args.get("batch_id") or "").strip() or None,
            )
        )

    @app.get("/api/inspections/<int:inspection_id>")
    def api_get_inspection(inspection_id: int):
        row = db.get_inspection(inspection_id)
        if row is None:
            return error(f"Inspection {inspection_id} not found", 404)
        return jsonify(row)

    @app.post("/api/inspections/<int:inspection_id>/resolve")
    def api_resolve_inspection(inspection_id: int):
        body = request.get_json(silent=True) or {}
        verdict = str(body.get("verdict", "")).strip().upper()
        reason = str(body.get("reason", "")).strip()
        resolved_by = str(body.get("resolved_by", "")).strip()
        if verdict not in (PASS, FAIL):
            return error("verdict must be PASS or FAIL", 400)
        if not reason or not resolved_by:
            return error("reason and resolved_by are required", 400)
        if len(reason) > 500 or len(resolved_by) > 100:
            return error("reason is limited to 500 and resolved_by to 100 characters", 400)
        try:
            row = db.resolve_review(inspection_id, verdict, reason, resolved_by)
        except LookupError as exc:
            return error(str(exc), 404)
        except ValueError as exc:
            return error(str(exc), 409)
        return jsonify(row)

    @app.get("/api/history/export")
    def api_history_export():
        rows = db.list_inspections(limit=2**31 - 1)  # exports are never truncated
        buf = io.StringIO()
        writer = csv.writer(buf)
        writer.writerow(
            [
                "id",
                "batch_id",
                "tile_size",
                "source_type",
                "verdict",
                "status",
                "ai_verdict",
                "rule_version",
                "model_name",
                "started_at",
                "ended_at",
                "edge_chipping_count",
                "surface_defect_count",
                "line_crack_count",
                "total_defects",
            ]
        )
        for r in rows:
            total = r["edge_chipping_count"] + r["surface_defect_count"] + r["line_crack_count"]
            writer.writerow(
                [
                    r["id"],
                    r["batch_id"],
                    r["tile_size"],
                    r.get("source_type", "line"),
                    r.get("verdict", "PASS"),
                    r.get("status") or "",
                    r.get("ai_verdict") or "",
                    r.get("rule_version") or "",
                    r.get("model_name") or "",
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
