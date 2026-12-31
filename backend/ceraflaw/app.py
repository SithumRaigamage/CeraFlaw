"""Flask HTTP API for the CeraFlaw desktop, mobile, and web app."""

from __future__ import annotations

import base64
import csv
import hashlib
import hmac
import io
import ipaddress
import logging
import re
import sqlite3
import tempfile
import threading
import time
from collections import OrderedDict, deque
from collections.abc import Iterator
from datetime import UTC, date, datetime
from pathlib import Path

import cv2
import numpy as np
from flask import Flask, Response, jsonify, request, send_file
from flask_cors import CORS
from PIL import Image, ImageOps, UnidentifiedImageError
from werkzeug.exceptions import HTTPException

from . import LICENSE, SOURCE_URL, __version__
from .alerts import AlertRules
from .backup import BackupInProgress, BackupManager, BackupScheduler, parse_backup_time
from .batches import validate_batch_id
from .config import BACKEND_DIR, Config, backup_dir_for
from .db import STATUSES, Database
from .detector import DefectCounter, PredictFn, inspect_image, load_classes, yolo_predictor
from .handoff import HandoffScheduler
from .quality import assess_photo
from .shifts import (
    check_timezone,
    parse_shifts,
    previous_shift,
    resolve_shift,
    shift_window,
    shifts_between,
)
from .verdict import (
    FAIL,
    INCOMPLETE,
    PASS,
    REVIEW,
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
ALERTS_KEY = "alerts"
MAX_PAGE = 1000
# Each MJPEG viewer holds one of Waitress's 8 threads for as long as it watches; past this
# many, new viewers get 503 and should poll /api/detection/frame, so API calls always have
# threads left (start, stop and status must never queue behind live views).
MAX_STREAM_CLIENTS = 4
# Default CORS: browser pages served from this machine only (any port). Desktop and mobile
# apps are not browsers and need no CORS; a web build served elsewhere needs
# CERAFLAW_CORS_ORIGINS. Other sites the operator visits cannot script the API.
LOCAL_ORIGINS = re.compile(r"^https?://(localhost|127\.0\.0\.1|\[::1\])(:\d+)?$")
# Wrong API keys: this many DIFFERENT wrong keys from one client address within the window
# lock it out (429) until the window passes, so a key cannot be brute-forced over the LAN.
# A missing key and repeats of the same stale key are not counted: an app polling with an
# old key must not lock out every operator who shares its address (NAT, proxy, Docker).
MAX_AUTH_FAILURES = 10
AUTH_WINDOW_SECONDS = 60.0
MAX_TRACKED_CLIENTS = 10_000
MAX_IMAGE_PIXELS = 40_000_000
_CSV_FORMULA_PREFIXES = ("=", "+", "-", "@", "\t", "\r")
ZERO_COUNTS = {"edge_chipping_count": 0, "surface_defect_count": 0, "line_crack_count": 0}

_sha_cache: dict[tuple[str, int, int], str] = {}
_sha_lock = threading.Lock()

try:  # HEIC photos from iPhones (rule V13)
    import pillow_heif

    pillow_heif.register_heif_opener()
except Exception:  # pragma: no cover - optional dependency
    log.info("pillow-heif is not installed; HEIC uploads will be rejected")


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


def config_alert_rules(config: Config) -> AlertRules:
    return AlertRules(
        enabled=config.alerts_enabled,
        batch_fail_rate_pct=config.batch_fail_rate_pct,
        batch_min_records=config.batch_min_records,
        line_defect_limit=config.line_defect_limit,
        crack_alert=config.crack_alert,
    ).validate()


class AlertRuleStore:
    """Current alert rules, shared by API threads."""

    def __init__(self, value: AlertRules) -> None:
        self._lock = threading.Lock()
        self._value = value

    def get(self) -> AlertRules:
        with self._lock:
            return self._value

    def set(self, value: AlertRules) -> None:
        with self._lock:
            self._value = value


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


def _raw_image_from_request() -> bytes | None:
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
    return raw or None


def _csv_cell(value: object) -> object:
    """Neutralise spreadsheet formula injection in exported CSV text cells."""
    if isinstance(value, str) and value.startswith(_CSV_FORMULA_PREFIXES):
        return f"'{value}"
    return value


def decode_image_bytes(raw: bytes, *, max_bytes: int | None = None) -> np.ndarray | None:
    """Decode JPEG, PNG or HEIC and apply EXIF orientation (rules V13, V22).

    ``max_bytes`` caps the decoded payload so a single request cannot force the
    backend to hold an arbitrarily large blob in memory (DoS guard).
    """
    if max_bytes is None:
        max_bytes = 20 * 1024 * 1024
    if len(raw) > max_bytes:
        log.warning("Rejected oversized image payload: %d bytes", len(raw))
        return None
    try:
        with Image.open(io.BytesIO(raw)) as img:
            if img.width * img.height > MAX_IMAGE_PIXELS:
                log.warning("Rejected oversized image: %dx%d pixels", img.width, img.height)
                return None
            img = ImageOps.exif_transpose(img)
            rgb = img.convert("RGB")
            frame = cv2.cvtColor(np.array(rgb), cv2.COLOR_RGB2BGR)
        return frame if frame.size else None
    except UnidentifiedImageError:
        pass  # not a format Pillow knows: try OpenCV below
    except Exception as exc:
        # Pillow knows the format but refused it (decompression bomb, truncated or corrupt
        # data). Never hand it to OpenCV, whose own limit is ~1e9 pixels (several GB).
        log.warning("Rejected image: %s", exc)
        return None
    try:  # fall back to OpenCV for formats Pillow cannot open
        buf = np.frombuffer(raw, dtype=np.uint8)
        frame = cv2.imdecode(buf, cv2.IMREAD_COLOR)
        if frame is not None and frame.shape[0] * frame.shape[1] > MAX_IMAGE_PIXELS:
            log.warning("Rejected oversized image: %dx%d pixels", frame.shape[1], frame.shape[0])
            return None
        return frame if frame is not None and frame.size else None
    except Exception:
        return None


def _host_name(host_header: str) -> str:
    """The host part of a ``Host`` header, lower case, without port or IPv6 brackets."""
    host = host_header.strip().lower()
    if host.startswith("["):  # [::1]:5000
        return host[1:].split("]", 1)[0]
    if host.count(":") == 1:
        return host.split(":", 1)[0]
    return host


def _is_loopback(host: str) -> bool:
    if host == "localhost":
        return True
    try:
        return ipaddress.ip_address(host).is_loopback
    except ValueError:
        return False


def _host_allowed(host_header: str, allowed: frozenset[str] = frozenset()) -> bool:
    """Whether a ``Host`` header names this station rather than someone else's domain.

    DNS rebinding makes a browser send requests for an attacker's domain to the station,
    always with that domain name in ``Host``. ``localhost`` and IP literals cannot be
    rebound, so they are always allowed (IP literals also cover the Android emulator's
    10.0.2.2 and phones using the station's LAN address). Other names must be listed in
    ``CERAFLAW_ALLOWED_HOSTS``; ``*`` there turns the check off.
    """
    if "*" in allowed:
        return True
    host = _host_name(host_header)
    if host == "localhost" or host in allowed:
        return True
    try:
        ipaddress.ip_address(host)
    except ValueError:
        return False
    return True


class AuthThrottle:
    """Counts distinct wrong API keys per client address in a sliding window."""

    def __init__(
        self,
        max_failures: int = MAX_AUTH_FAILURES,
        window: float = AUTH_WINDOW_SECONDS,
        clock=time.monotonic,
        max_clients: int = MAX_TRACKED_CLIENTS,
    ) -> None:
        self.max_failures = max_failures
        self.window = window
        self.clock = clock
        self.max_clients = max_clients
        self._lock = threading.Lock()
        # client -> (time, digest of the wrong key) in arrival order; least recent first
        self._failures: OrderedDict[str, deque[tuple[float, bytes]]] = OrderedDict()

    def _prune(self, client: str, now: float) -> deque[tuple[float, bytes]] | None:
        entries = self._failures.get(client)
        if entries is None:
            return None
        while entries and now - entries[0][0] >= self.window:
            entries.popleft()
        if not entries:
            del self._failures[client]
            return None
        return entries

    def retry_after(self, client: str) -> int:
        """Seconds until ``client`` may try again, or 0 when it is not locked out."""
        with self._lock:
            now = self.clock()
            entries = self._prune(client, now)
            if entries is None or len(entries) < self.max_failures:
                return 0
            return max(1, int(self.window - (now - entries[0][0])) + 1)

    def failed(self, client: str, supplied: bytes) -> None:
        """Record a wrong key; the same wrong key again within the window counts once."""
        if not supplied:
            return
        digest = hashlib.sha256(supplied).digest()
        with self._lock:
            now = self.clock()
            entries = self._prune(client, now)
            if entries is None:
                entries = self._failures[client] = deque()
            elif any(d == digest for _, d in entries):
                self._failures.move_to_end(client)
                return
            entries.append((now, digest))
            self._failures.move_to_end(client)
            while len(self._failures) > self.max_clients:  # bound memory, O(1) per call
                self._failures.popitem(last=False)


def _bool_arg(name: str, default: bool = False) -> bool:
    raw = request.args.get(name)
    if raw is None:
        return default
    return raw.strip().lower() in {"1", "true", "yes", "on"}


def _field(name: str, default: object = None) -> object:
    """Read a field from multipart form or JSON body."""
    if name in request.form:
        return request.form.get(name)
    body = request.get_json(silent=True)
    if isinstance(body, dict) and name in body:
        return body.get(name)
    return default


def _flag_value(raw: object) -> bool:
    if isinstance(raw, bool):
        return raw
    return str(raw).strip().lower() in {"1", "true", "yes", "on"}


def create_app(
    config: Config | None = None,
    worker: DetectionWorker | None = None,
    db: Database | None = None,
    predictor: PredictFn | None = None,
) -> Flask:
    config = config or Config()
    shifts = parse_shifts(config.shifts)
    check_timezone(config.timezone)
    db = db or Database(config.db_path)
    if db.recovered_runs:
        log.warning("Marked %d interrupted run(s) as INCOMPLETE", db.recovered_runs)

    if db.path == ":memory:":
        image_dir = Path(tempfile.mkdtemp(prefix="ceraflaw-images-"))
    else:
        image_dir = Path(db.path).parent / "images"
    image_dir.mkdir(parents=True, exist_ok=True)

    # CF-2308: created here, started by __main__ (tests and imports never back up)
    backup_dir = (
        Path(tempfile.mkdtemp(prefix="ceraflaw-backups-"))
        if db.path == ":memory:" and not config.backup_dir
        else backup_dir_for(config)
    )
    backups = BackupManager(db, image_dir, backup_dir, config.backup_retention_days)
    backup_scheduler = BackupScheduler(
        backups, parse_backup_time(config.backup_time), config.timezone
    )

    thresholds = ThresholdStore(config_thresholds(config))
    saved = db.get_setting(THRESHOLDS_KEY)
    if saved:
        try:
            thresholds.set(thresholds.get().updated(saved))
        except (TypeError, ValueError):
            log.warning("Ignoring invalid saved thresholds %r", saved)

    alert_rules = AlertRuleStore(config_alert_rules(config))
    saved_alerts = db.get_setting(ALERTS_KEY)
    if saved_alerts:
        try:
            alert_rules.set(alert_rules.get().updated(saved_alerts))
        except (TypeError, ValueError):
            log.warning("Ignoring invalid saved alert rules %r", saved_alerts)

    owns_worker = worker is None
    active_worker = worker or build_worker(config, thresholds=thresholds)

    app = Flask(__name__)
    app.config["MAX_CONTENT_LENGTH"] = config.max_upload_mb * 1024 * 1024
    raw_origins = config.cors_origins.strip()
    origins: str | list[str | re.Pattern[str]]
    if raw_origins == "*":
        origins = "*"
    elif raw_origins:
        origins = [o.strip() for o in raw_origins.split(",") if o.strip()]
    else:
        origins = [LOCAL_ORIGINS]
    CORS(app, origins=origins)
    allowed_hosts = frozenset(
        h.strip().lower() for h in config.allowed_hosts.split(",") if h.strip()
    )
    throttle = AuthThrottle()
    lan_bind = not _is_loopback(config.host)
    if lan_bind and not config.api_key:
        log.warning(
            "Binding to non-localhost host %r without CERAFLAW_API_KEY; "
            "set CERAFLAW_API_KEY and use TLS for untrusted networks",
            config.host,
        )
    if lan_bind and raw_origins == "*":
        log.warning(
            "CORS is open to all origins on a non-localhost host %r; "
            "set CERAFLAW_CORS_ORIGINS to the app origins",
            config.host,
        )
    state: dict[str, object] = {
        "inspection_id": None,
        "batch_id": None,
        "tile_size": None,
        "model_path": config.model_path,
        "predictor": predictor,
        "class_names": None,
        "run_thresholds": None,
        "run_provenance": None,
        "run_operator": None,
        "run_station": None,
        "run_shift": None,
        "run_shift_date": None,
    }
    # start/stop/model switch/threshold changes must not interleave (Waitress runs
    # requests on several threads); inference shares one model, which is not
    # thread-safe, so spot-checks are serialised too
    run_lock = threading.RLock()
    state_lock = threading.Lock()
    predict_lock = threading.Lock()
    stream_slots = threading.BoundedSemaphore(MAX_STREAM_CLIENTS)

    def error(message: str, status: int):
        return jsonify({"error": message}), status

    @app.before_request
    def check_host():
        # DNS-rebinding guard on every bind: in Docker the backend binds 0.0.0.0 even when
        # only the host's loopback can reach it, so the bind address proves nothing
        if not _host_allowed(request.host, allowed_hosts):
            return error("Host not allowed", 403)
        return None

    @app.before_request
    def require_api_key():
        if request.method == "OPTIONS":
            return None
        # every route but health, including the legacy "/" and "/get_counts" (they start
        # and stop runs, so they must not bypass the key)
        if not config.api_key or request.path == "/api/health":
            return None
        client = request.remote_addr or "unknown"
        wait = throttle.retry_after(client)
        if wait:
            response = jsonify({"error": "Too many wrong API keys; try again later"})
            response.headers["Retry-After"] = str(wait)
            return response, 429
        supplied = request.headers.get("X-API-Key", "")
        # compare bytes: compare_digest raises TypeError on non-ASCII str (a 500). WSGI
        # gives header values as latin-1 text of the raw bytes, so re-encode that way and
        # match the key's UTF-8 bytes (what a client sending the key as UTF-8 puts on the wire)
        wire = supplied.encode("latin-1", errors="replace")
        if not hmac.compare_digest(wire, config.api_key.encode()):
            throttle.failed(client, wire)
            log.warning("Wrong or missing API key from %s for %s", client, request.path)
            return error("API key required (X-API-Key)", 401)
        return None

    @app.after_request
    def security_headers(response: Response) -> Response:
        response.headers.setdefault("X-Content-Type-Options", "nosniff")
        response.headers.setdefault("X-Frame-Options", "DENY")
        response.headers.setdefault("Referrer-Policy", "no-referrer")
        return response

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

    def provenance(model_path: Path | None = None) -> dict:
        th = thresholds.get()
        path = model_path or state["model_path"]
        return {
            "rule_version": RULE_VERSION,
            "detection_conf": th.detection,
            "review_conf": th.review,
            "fail_conf": th.fail,
            "model_name": Path(path).name,  # type: ignore[arg-type]
            "model_sha256": model_sha256(path),  # type: ignore[arg-type]
        }

    def live_verdict() -> str | None:
        with state_lock:
            insp_id = state["inspection_id"]
            run_th = state["run_thresholds"]
        if insp_id is None:
            return None
        # V16: a running inspection keeps the thresholds it started with
        run_th = run_th or thresholds.get()
        crack_confs = getattr(active_worker, "crack_confidences", [])
        return line_run_verdict(active_worker.counts, run_th, crack_confs)  # type: ignore[arg-type]

    def resolve_operator(raw: object) -> str:
        name = str(raw or "").strip()
        if not name:
            raise ValueError("operator is required")
        if len(name) > 100:
            raise ValueError("operator must be at most 100 characters")
        return name

    def status_payload() -> dict:
        with state_lock:
            snap = dict(state)
        insp_id = snap["inspection_id"]
        run_th = snap["run_thresholds"] or thresholds.get()
        if insp_id is None:
            verdict = None
        else:
            crack_confs = getattr(active_worker, "crack_confidences", [])
            verdict = line_run_verdict(active_worker.counts, run_th, crack_confs)  # type: ignore[arg-type]
        return {
            "running": active_worker.running,
            "inspection_id": insp_id,
            "batch_id": snap["batch_id"],
            "tile_size": snap["tile_size"],
            "operator": snap["run_operator"],
            "station": snap["run_station"],
            "shift": snap["run_shift"],
            "counts": active_worker.counts,
            "error": active_worker.error,
            "active_model": Path(snap["model_path"]).name,  # type: ignore[arg-type]
            "live_verdict": verdict,
            "alert": verdict == FAIL,
            "run_fail_defects": run_th.run_fail_defects,  # type: ignore[union-attr]
        }

    def start(
        batch_id: str,
        tile_size: str,
        source: str | None = None,
        *,
        operator: str = "",
        station: str | None = None,
        confirm_tile_size: bool = False,
        require_operator: bool = True,
    ):
        nonlocal active_worker
        try:
            clean_batch = validate_batch_id(batch_id, config.batch_pattern or None)
            op = resolve_operator(operator) if require_operator else (operator or "unknown")
        except ValueError as exc:
            return error(str(exc), 400)
        tile_size = tile_size.strip()
        if not tile_size:
            return error("tile_size is required", 400)
        with run_lock:
            if active_worker.running or state["inspection_id"] is not None:
                return error("Detection is already running", 409)
            existing_sizes = db.batch_tile_sizes(clean_batch)
            if existing_sizes and tile_size not in existing_sizes and not confirm_tile_size:
                # B3: warn and require confirmation when a batch changes tile size
                return (
                    jsonify(
                        {
                            "error": (
                                f"Batch {clean_batch} was recorded with tile size "
                                f"{', '.join(existing_sizes)}; confirm to use {tile_size}"
                            ),
                            "warning": "tile_size_mismatch",
                            "existing_tile_sizes": existing_sizes,
                        }
                    ),
                    409,
                )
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
            shift_name, shift_day = resolve_shift(datetime.now(UTC), config.timezone, shifts)
            run_station = (station or config.station_name).strip() or config.station_name
            run_provenance = provenance()
            run_thresholds = thresholds.get()
            inspection_id = db.start_inspection(
                clean_batch,
                tile_size,
                provenance=run_provenance,
                operator=op,
                station=run_station,
                shift=shift_name,
                shift_date=shift_day,
                is_demo=source == "demo",
            )
            if hasattr(active_worker, "on_progress"):
                active_worker.on_progress = lambda counts: db.checkpoint(inspection_id, counts)
            with state_lock:
                state.update(
                    inspection_id=inspection_id,
                    batch_id=clean_batch,
                    tile_size=tile_size,
                    run_thresholds=run_thresholds,
                    run_provenance=run_provenance,
                    run_operator=op,
                    run_station=run_station,
                    run_shift=shift_name,
                    run_shift_date=shift_day,
                )
            return jsonify(status_payload()), 201

    def stop():
        with run_lock:
            if state["inspection_id"] is None and not active_worker.running:
                return error("Detection is not running", 409)
            # the video source may already have ended on its own; still save the run
            counts = active_worker.stop() if active_worker.running else active_worker.counts
            verdict = live_verdict()
            failed = active_worker.error is not None
            frames = getattr(active_worker, "frames_processed", None)
            zero_frames = frames is not None and frames == 0
            incomplete = failed or zero_frames  # V12, V17
            if state["inspection_id"] is not None:
                insp_id = int(state["inspection_id"])  # type: ignore[arg-type]
                db.finish_inspection(
                    insp_id,
                    counts,
                    verdict,
                    incomplete=incomplete,
                )
                if not incomplete:
                    db.evaluate_inspection_alerts(insp_id, alert_rules.get())
            result = {
                **status_payload(),
                "counts": counts,
                "verdict": INCOMPLETE if incomplete else verdict,
            }
            with state_lock:
                state.update(
                    inspection_id=None,
                    batch_id=None,
                    tile_size=None,
                    run_thresholds=None,
                    run_provenance=None,
                    run_operator=None,
                    run_station=None,
                    run_shift=None,
                    run_shift_date=None,
                )
            return jsonify(result), 200

    # ---- API v1 ---------------------------------------------------------

    @app.get("/api/health")
    def health():
        return jsonify(
            {
                "status": "ok",
                "version": __version__,
                "active_model": active_model_name(),
                "station": config.station_name,
                "server_time": datetime.now(UTC).isoformat(timespec="seconds"),
                "license": LICENSE,
                "source_url": SOURCE_URL,
            }
        )

    @app.post("/api/detection/start")
    def api_start():
        body = request.get_json(silent=True) or {}
        return start(
            str(body.get("batch_id", "")),
            str(body.get("tile_size", "")),
            str(body["source"]) if body.get("source") else None,
            operator=str(body.get("operator", "")),
            station=str(body.get("station")) if body.get("station") else None,
            confirm_tile_size=_flag_value(body.get("confirm_tile_size", False)),
        )

    @app.post("/api/detection/stop")
    def api_stop():
        return stop()

    @app.get("/api/detection/status")
    def api_status():
        return jsonify(status_payload())

    @app.get("/api/detection/stream")
    def api_stream():
        if not stream_slots.acquire(blocking=False):
            return error(
                f"Too many live views (limit {MAX_STREAM_CLIENTS}); "
                "poll /api/detection/frame instead",
                503,
            )
        worker = active_worker
        released = threading.Event()

        def release_slot() -> None:
            # WSGI close: runs when the run ends or the viewer disconnects, even before the
            # first frame was sent (an unstarted generator never runs a finally block)
            if not released.is_set():
                released.set()
                stream_slots.release()

        def frames() -> Iterator[bytes]:
            # send each frame once; wait on condition when supported instead of busy-polling
            last_id = -1
            wait_fn = getattr(worker, "wait_for_frame", None)
            while worker.running:
                if wait_fn is not None:
                    frame_id, jpeg = wait_fn(last_id, timeout=0.5)
                    if jpeg and frame_id != last_id:
                        last_id = frame_id
                        yield b"--frame\r\nContent-Type: image/jpeg\r\n\r\n" + jpeg + b"\r\n"
                else:
                    frame_id = getattr(worker, "frame_id", None)
                    jpeg = worker.latest_jpeg
                    if jpeg and frame_id != last_id:
                        last_id = frame_id if frame_id is not None else last_id
                        yield b"--frame\r\nContent-Type: image/jpeg\r\n\r\n" + jpeg + b"\r\n"
                    time.sleep(0.03)

        response = Response(frames(), mimetype="multipart/x-mixed-replace; boundary=frame")
        response.call_on_close(release_slot)
        return response

    @app.get("/api/detection/frame")
    def api_frame():
        jpeg = active_worker.latest_jpeg
        if jpeg is None:
            return error("No frame available yet", 404)
        return Response(jpeg, mimetype="image/jpeg", headers={"Cache-Control": "no-store"})

    @app.post("/api/inspect/image")
    def api_inspect_image():
        raw = _raw_image_from_request()
        frame = (
            decode_image_bytes(raw, max_bytes=config.max_upload_mb * 1024 * 1024) if raw else None
        )
        if frame is None:
            return error("A valid JPEG, PNG or HEIC image is required", 400)

        try:
            batch_id = validate_batch_id(
                _field("batch_id", "SPOT-CHECK"), config.batch_pattern or None
            )
            operator = resolve_operator(_field("operator", ""))
        except ValueError as exc:
            return error(str(exc), 400)
        tile_size = str(_field("tile_size", "60x60")).strip() or "60x60"
        station = str(_field("station", "") or config.station_name).strip()
        if len(station) > 100:
            return error("station must be at most 100 characters", 400)
        should_save = str(_field("save", True)).strip().lower() not in {"false", "0", "no"}
        is_demo = _flag_value(_field("is_demo", False)) or str(
            _field("source", "")
        ).strip().lower() in {"demo", "sample", "training"}
        override_by = str(_field("override_by", "") or "").strip()
        override_reason = str(_field("override_reason", "") or "").strip()

        quality = assess_photo(frame)
        overridden = False
        if not quality.ok:
            if not (override_by and override_reason):
                # V1, V6, V22: unusable photo gets RETAKE and nothing is saved
                return jsonify(
                    {
                        "verdict": "RETAKE",
                        "ai_verdict": None,
                        "reason": quality.reason,
                        "quality": quality.as_dict(),
                        "batch_id": batch_id,
                        "tile_size": tile_size,
                        "inspection_id": None,
                        "saved": False,
                    }
                )
            overridden = True  # V25: supervisor override with a recorded reason

        th = thresholds.get()
        t0 = time.perf_counter()
        try:
            names = class_names()
            if not names:
                return error("Class list is empty or missing", 500)  # V18
            with predict_lock:
                annotated, report = inspect_image(
                    frame,
                    get_predictor(),
                    names,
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
        jpeg_bytes = buf.tobytes()

        record_provenance = provenance()
        shift_name, shift_day = resolve_shift(datetime.now(UTC), config.timezone, shifts)
        inspection_id = None
        if should_save:
            inspection_id = db.record_spot_check(
                batch_id,
                tile_size,
                report["counts"],
                report["verdict"],
                provenance=record_provenance,
                operator=operator,
                station=station,
                shift=shift_name,
                shift_date=shift_day,
                is_demo=is_demo,
                retake_override_by=override_by if overridden else None,
                retake_override_reason=override_reason if overridden else None,
            )
            try:
                image_path = image_dir / f"{inspection_id}.jpg"
                image_path.write_bytes(jpeg_bytes)
                db.set_image_path(inspection_id, str(image_path))
            except OSError:
                log.exception("Could not save evidence image")
            db.evaluate_inspection_alerts(inspection_id, alert_rules.get())

        return jsonify(
            {
                **report,
                "ai_verdict": report["verdict"],
                "rule_version": RULE_VERSION,
                "thresholds": th.as_dict(),
                "model_sha256": record_provenance["model_sha256"],
                "batch_id": batch_id,
                "tile_size": tile_size,
                "operator": operator,
                "station": station,
                "shift": shift_name,
                "shift_date": shift_day,
                "is_demo": is_demo,
                "quality": quality.as_dict(),
                "retake_override": (
                    {"by": override_by, "reason": override_reason} if overridden else None
                ),
                "inspection_id": inspection_id,
                "saved": should_save,
                "model": active_model_name(),
                "inference_ms": elapsed_ms,
                "annotated_image_base64": base64.b64encode(jpeg_bytes).decode("ascii"),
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
        if not name or name != Path(name).name or ".." in name or "\x00" in name:
            return error("model is required", 400)
        with run_lock:
            if active_worker.running or state["inspection_id"] is not None:
                return error("Cannot switch model while detection is running", 409)
            models_dir = Path(state["model_path"]).parent  # type: ignore[arg-type]
            candidate = (models_dir / name).resolve()
            if (
                candidate.parent != models_dir.resolve()
                or candidate.suffix.lower() != ".pt"
                or not candidate.is_file()
            ):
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

    # ---- alert settings and inbox (CF-1902, CF-1905) ---------------------

    def alerts_settings_payload() -> dict:
        return {**alert_rules.get().as_dict(), "customised": bool(db.get_setting(ALERTS_KEY))}

    @app.get("/api/settings/alerts")
    def api_get_alert_settings():
        return jsonify(alerts_settings_payload())

    @app.put("/api/settings/alerts")
    def api_put_alert_settings():
        body = request.get_json(silent=True)
        if not isinstance(body, dict) or not body:
            return error("A JSON object with at least one setting is required", 400)
        body.pop("customised", None)
        try:
            updated = alert_rules.get().updated(body)
        except ValueError as exc:
            return error(str(exc), 400)
        alert_rules.set(updated)
        saved = db.get_setting(ALERTS_KEY) or {}
        db.set_setting(ALERTS_KEY, {**saved, **body})
        log.info("Alert rules changed to %s", updated)
        return jsonify(alerts_settings_payload())

    @app.delete("/api/settings/alerts")
    def api_reset_alert_settings():
        db.delete_setting(ALERTS_KEY)
        alert_rules.set(config_alert_rules(config))
        return jsonify(alerts_settings_payload())

    @app.get("/api/alerts")
    def api_list_alerts():
        ack_raw = request.args.get("acknowledged")
        res_raw = request.args.get("resolved")
        try:
            limit = int_arg("limit", 100, 1, MAX_PAGE)
            offset = int_arg("offset", 0, 0, 2**31)
            return jsonify(
                db.list_alerts(
                    acknowledged=_flag_value(ack_raw) if ack_raw is not None else None,
                    resolved=_flag_value(res_raw) if res_raw is not None else None,
                    batch_id=(request.args.get("batch_id") or "").strip() or None,
                    rule=(request.args.get("rule") or "").strip() or None,
                    severity=(request.args.get("severity") or "").strip() or None,
                    limit=limit,
                    offset=offset,
                )
            )
        except ValueError as exc:
            return error(str(exc), 400)

    @app.post("/api/alerts/<int:alert_id>/acknowledge")
    def api_acknowledge_alert(alert_id: int):
        body = request.get_json(silent=True) or {}
        ack_by = str(body.get("acknowledged_by", "")).strip()
        if not ack_by:
            return error("acknowledged_by is required", 400)
        if len(ack_by) > 100:
            return error("acknowledged_by must be at most 100 characters", 400)
        comment = str(body.get("comment") or "").strip()[:500] or None
        try:
            alert = db.acknowledge_alert(alert_id, ack_by, comment)
        except LookupError as exc:
            return error(str(exc), 404)
        except ValueError as exc:
            return error(str(exc), 409)
        return jsonify(alert)

    @app.get("/api/analytics/summary")
    def api_analytics_summary():
        return jsonify(db.summary(include_demo=_bool_arg("include_demo") or _bool_arg("show_demo")))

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
            return jsonify(
                db.list_inspections(
                    limit=limit,
                    offset=offset,
                    verdict=verdict,
                    status=status,
                    batch_id=(request.args.get("batch_id") or "").strip() or None,
                    shift=request.args.get("shift") or None,
                    shift_date=request.args.get("shift_date") or None,
                    date_from=request.args.get("date_from") or None,
                    date_to=request.args.get("date_to") or None,
                    include_demo=_bool_arg("include_demo"),
                    include_deleted=_bool_arg("include_deleted"),
                )
            )
        except ValueError as exc:
            return error(str(exc), 400)

    # ---- batch traceability (CF-2504) ------------------------------------

    @app.get("/api/batches/<path:batch_id>")
    def api_get_batch(batch_id: str):
        try:
            clean = validate_batch_id(batch_id, config.batch_pattern or None)
        except ValueError as exc:
            return error(str(exc), 400)
        include_demo = _bool_arg("include_demo")
        return jsonify(db.batch_summary(clean, include_demo=include_demo))

    @app.post("/api/batches/merge")
    def api_merge_batches():
        body = request.get_json(silent=True) or {}
        by = str(body.get("corrected_by", "")).strip()
        if not by:
            return error("corrected_by is required", 400)
        try:
            source = validate_batch_id(body.get("source"), config.batch_pattern or None)
            target = validate_batch_id(body.get("target"), config.batch_pattern or None)
            merged = db.merge_batches(
                source, target, by, str(body.get("reason") or "").strip() or None
            )
        except ValueError as exc:
            return error(str(exc), 400)
        return jsonify({"source": source, "target": target, "merged": merged})

    # ---- inspection record actions ---------------------------------------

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
        if row.get("batch_id") and not row.get("is_demo"):
            db.evaluate_batch_alerts(row["batch_id"], alert_rules.get(), station=row.get("station"))
        return jsonify(row)

    @app.post("/api/inspections/<int:inspection_id>/reopen")
    def api_reopen_inspection(inspection_id: int):
        body = request.get_json(silent=True) or {}
        reason = str(body.get("reason", "")).strip()
        reopened_by = str(body.get("reopened_by", "")).strip()
        if not reason or not reopened_by:
            return error("reason and reopened_by are required", 400)
        try:
            row = db.reopen_review(inspection_id, reason[:500], reopened_by[:100])
        except LookupError as exc:
            return error(str(exc), 404)
        except ValueError as exc:
            return error(str(exc), 409)
        if row.get("batch_id") and not row.get("is_demo"):
            db.evaluate_batch_alerts(row["batch_id"], alert_rules.get(), station=row.get("station"))
        return jsonify(row)

    @app.delete("/api/inspections/<int:inspection_id>")
    def api_delete_inspection(inspection_id: int):
        body = request.get_json(silent=True) or {}
        reason = str(body.get("reason", "")).strip()
        deleted_by = str(body.get("deleted_by", "")).strip()
        if not reason or not deleted_by:
            return error("reason and deleted_by are required", 400)
        try:
            row = db.delete_inspection(inspection_id, reason[:500], deleted_by[:100])
        except LookupError as exc:
            return error(str(exc), 404)
        except ValueError as exc:
            return error(str(exc), 409)
        if row.get("batch_id") and not row.get("is_demo"):
            db.evaluate_batch_alerts(row["batch_id"], alert_rules.get(), station=row.get("station"))
        return jsonify(row)

    @app.post("/api/inspections/<int:inspection_id>/restore")
    def api_restore_inspection(inspection_id: int):
        try:
            row = db.restore_inspection(inspection_id)
        except LookupError as exc:
            return error(str(exc), 404)
        except ValueError as exc:
            return error(str(exc), 409)
        if row.get("batch_id") and not row.get("is_demo"):
            db.evaluate_batch_alerts(row["batch_id"], alert_rules.get(), station=row.get("station"))
        return jsonify(row)

    @app.post("/api/inspections/<int:inspection_id>/batch")
    def api_correct_batch(inspection_id: int):
        body = request.get_json(silent=True) or {}
        corrected_by = str(body.get("corrected_by", "")).strip()
        if not corrected_by:
            return error("corrected_by is required", 400)
        try:
            new_id = validate_batch_id(body.get("batch_id"), config.batch_pattern or None)
            row = db.correct_batch(
                inspection_id,
                new_id,
                corrected_by[:100],
                str(body.get("reason") or "").strip()[:500] or None,
            )
        except LookupError as exc:
            return error(str(exc), 404)
        except ValueError as exc:
            return error(str(exc), 400)
        return jsonify(row)

    @app.post("/api/inspections/<int:inspection_id>/demo")
    def api_mark_demo(inspection_id: int):
        body = request.get_json(silent=True) or {}
        if "is_demo" not in body:
            return error("is_demo true or false is required", 400)
        try:
            row = db.set_demo(inspection_id, _flag_value(body["is_demo"]))
        except LookupError as exc:
            return error(str(exc), 404)
        return jsonify(row)

    @app.post("/api/inspections/<int:inspection_id>/takeover")
    def api_takeover_inspection(inspection_id: int):
        body = request.get_json(silent=True) or {}
        operator = str(body.get("operator", "")).strip()
        if not operator:
            return error("operator is required", 400)
        try:
            row = db.takeover_inspection(inspection_id, operator[:100])
        except LookupError as exc:
            return error(str(exc), 404)
        except ValueError as exc:
            return error(str(exc), 409)
        return jsonify(row)

    @app.get("/api/inspections/<int:inspection_id>/image")
    def api_inspection_image(inspection_id: int):
        row = db.get_inspection(inspection_id)
        if row is None:
            return error(f"Inspection {inspection_id} not found", 404)
        stored = row.get("image_path")
        if not stored:
            return error("No evidence image is stored for this inspection", 404)
        path = Path(stored).resolve()
        if path.parent != image_dir.resolve() or not path.is_file():
            return error("Evidence image is missing", 404)
        return send_file(path, mimetype="image/jpeg", max_age=0)

    # ---- handoff and notes (CF-2506) -------------------------------------

    @app.get("/api/handoff")
    def api_handoff():
        raw_at = request.args.get("at")
        try:
            if raw_at:
                now = datetime.fromisoformat(raw_at.replace("Z", "+00:00"))
                if now.tzinfo is None:
                    now = now.replace(tzinfo=UTC)
                now = now.astimezone(UTC)
            else:
                now = datetime.now(UTC)
            return jsonify(build_handoff(now))
        except ValueError as exc:
            return error(str(exc), 400)

    @app.get("/api/handoffs")
    def api_list_handoffs():
        try:
            limit = int(request.args.get("limit", 30))
        except ValueError:
            return error("limit must be an integer", 400)
        return jsonify(db.list_handoff_snapshots(limit=min(max(limit, 1), 500)))

    @app.get("/api/handoffs/<shift_date>/<shift_name>")
    def api_get_handoff(shift_date: str, shift_name: str):
        try:
            date.fromisoformat(shift_date)
        except ValueError:
            return error("shift_date must be YYYY-MM-DD", 400)
        snapshot = db.get_handoff_snapshot(shift_name, shift_date)
        if snapshot is None:
            return error(f"No saved handoff for shift {shift_name} on {shift_date}", 404)
        return jsonify(snapshot)

    def build_handoff(now: datetime) -> dict:
        """Summary of the shift that ended most recently at ``now`` (S4, S9 to S12, S15)."""
        shift, day = previous_shift(now, config.timezone, shifts)
        starts_at, ends_at = shift_window(shift, day, config.timezone)
        records = db.list_inspections(limit=2**31 - 1, shift=shift.name, shift_date=day.isoformat())
        running = db.list_inspections(limit=1000, status="running")
        open_reviews = db.list_inspections(limit=2**31 - 1, verdict=REVIEW)
        shift_by_name = {s.name: s for s in shifts}
        for row in open_reviews:
            # Age counts from the start of the record's own shift (S10), so a record
            # entered late or a clock that has moved on does not reset its age.
            started = None
            row_shift = shift_by_name.get(row.get("shift") or "")
            if row_shift is not None and row.get("shift_date"):
                try:
                    started, _ = shift_window(
                        row_shift, date.fromisoformat(row["shift_date"]), config.timezone
                    )
                except ValueError:
                    started = None
            if started is None:
                started = datetime.fromisoformat(row["started_at"])
                if started.tzinfo is None:
                    started = started.replace(tzinfo=UTC)
            row["age_shifts"] = shifts_between(started, ends_at, shifts)
        incomplete_runs = [r for r in records if r["status"] == "incomplete"]
        by_verdict = {PASS: 0, REVIEW: 0, FAIL: 0, INCOMPLETE: 0}
        defects_by_type = dict(ZERO_COUNTS)
        for row in records:
            key = row["final_verdict"] or INCOMPLETE
            by_verdict[key] = by_verdict.get(key, 0) + 1
            for count_key in ZERO_COUNTS:
                defects_by_type[count_key] += int(row[count_key] or 0)
        window_start = starts_at.isoformat(timespec="seconds")
        window_end = ends_at.isoformat(timespec="seconds")
        notes = [
            n
            for n in db.list_notes()
            if (window_start <= (n.get("created_at") or "") < window_end) or n["carry_over"]
        ]
        return {
            "shift": {
                "name": shift.name,
                "date": day.isoformat(),
                "starts_at": window_start,
                "ends_at": window_end,
            },
            "inspections_by_verdict": by_verdict,
            "defects_by_type": defects_by_type,
            "running": running,
            "open_reviews": open_reviews,
            "incomplete_runs": incomplete_runs,
            "notes": notes,
            "message": None if records else "No inspections this shift",
            "generated_at": now.isoformat(timespec="seconds"),
        }

    @app.get("/api/notes")
    def api_list_notes():
        inspection_raw = request.args.get("inspection_id")
        try:
            inspection_id = int(inspection_raw) if inspection_raw else None
        except ValueError:
            return error("inspection_id must be an integer", 400)
        carry = request.args.get("carry_over")
        return jsonify(
            db.list_notes(
                batch_id=request.args.get("batch_id") or None,
                inspection_id=inspection_id,
                carry_over=_flag_value(carry) if carry is not None else None,
            )
        )

    @app.post("/api/notes")
    def api_add_note():
        body = request.get_json(silent=True) or {}
        title = str(body.get("title", "")).strip()
        message = str(body.get("message", "")).strip()
        author = str(body.get("author", "")).strip()
        if not title or not message:
            return error("title and message are required", 400)
        if not author:
            return error("author is required", 400)
        batch_raw = body.get("batch_id")
        try:
            batch_id = (
                validate_batch_id(batch_raw, config.batch_pattern or None) if batch_raw else None
            )
        except ValueError as exc:
            return error(str(exc), 400)
        inspection_id = body.get("inspection_id")
        if inspection_id is not None and not isinstance(inspection_id, int):
            return error("inspection_id must be an integer", 400)
        note = db.add_note(
            title[:200],
            message[:2000],
            author=author[:100],
            batch_id=batch_id,
            inspection_id=inspection_id,
            carry_over=_flag_value(body.get("carry_over", False)),
        )
        return jsonify(note), 201

    @app.delete("/api/notes/<int:note_id>")
    def api_delete_note(note_id: int):
        try:
            db.delete_note(note_id)
        except LookupError as exc:
            return error(str(exc), 404)
        return "", 204

    # ---- backups (CF-2308) -----------------------------------------------

    @app.get("/api/backups")
    def api_list_backups():
        return jsonify(
            {
                "enabled": config.backup_enabled,
                "schedule_time": config.backup_time,
                "timezone": config.timezone,
                "retention_days": backups.retention_days,
                "next_run": (
                    backup_scheduler.next_run().isoformat(timespec="seconds")
                    if config.backup_enabled
                    else None
                ),
                "running": backups.running,
                "last_error": backups.last_error,
                "backups": backups.list(),
            }
        )

    @app.post("/api/backups")
    def api_create_backup():
        try:
            entry = backups.create()
        except BackupInProgress as exc:
            return error(str(exc), 409)
        except (OSError, sqlite3.Error) as exc:
            log.exception("Backup failed")
            return error(f"Backup failed: {exc}", 500)
        return jsonify(entry), 201

    @app.get("/api/backups/<name>")
    def api_download_backup(name: str):
        path = backups.path_for(name)
        if path is None:
            return error(f"Backup {name!r} not found", 404)
        return send_file(path, mimetype="application/zip", as_attachment=True, download_name=name)

    @app.post("/api/backups/<name>/verify")
    def api_verify_backup(name: str):
        try:
            return jsonify(backups.verify(name))
        except LookupError as exc:
            return error(str(exc), 404)

    # ---- export and history protection (CF-2508) -------------------------

    def export_csv(rows: list[dict]) -> str:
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
                "final_verdict",
                "rule_version",
                "model_name",
                "operator",
                "station",
                "shift",
                "shift_date",
                "is_demo",
                "started_at",
                "ended_at",
                "edge_chipping_count",
                "surface_defect_count",
                "line_crack_count",
                "total_defects",
                "resolved_by",
                "resolution_reason",
            ]
        )
        for r in rows:
            total = r["edge_chipping_count"] + r["surface_defect_count"] + r["line_crack_count"]
            writer.writerow(
                [
                    _csv_cell(v)
                    for v in (
                        r["id"],
                        r["batch_id"],
                        r["tile_size"],
                        r.get("source_type", "line"),
                        r.get("verdict", ""),
                        r.get("status") or "",
                        r.get("ai_verdict") or "",
                        r.get("final_verdict") or "",
                        r.get("rule_version") or "",
                        r.get("model_name") or "",
                        r.get("operator") or "",
                        r.get("station") or "",
                        r.get("shift") or "",
                        r.get("shift_date") or "",
                        int(r.get("is_demo") or 0),
                        r["started_at"],
                        r.get("ended_at") or "",
                        r["edge_chipping_count"],
                        r["surface_defect_count"],
                        r["line_crack_count"],
                        total,
                        r.get("resolved_by") or "",
                        r.get("resolution_reason") or "",
                    )
                ]
            )
        return buf.getvalue()

    @app.get("/api/history/export")
    def api_history_export():
        verdict = request.args.get("verdict") or None
        if verdict and verdict not in (*VERDICTS, INCOMPLETE):
            return error("verdict must be PASS, REVIEW, FAIL or INCOMPLETE", 400)
        rows = db.list_inspections(
            limit=2**31 - 1,
            batch_id=(request.args.get("batch_id") or "").strip() or None,
            verdict=verdict,
            include_demo=_bool_arg("include_demo"),
            include_deleted=_bool_arg("include_deleted"),
        )
        return Response(
            export_csv(rows),
            mimetype="text/csv",
            headers={"Content-Disposition": "attachment; filename=ceraflaw-history.csv"},
        )

    @app.delete("/api/history")
    def api_clear_history():
        if not config.allow_purge:
            return error(
                "Clearing all history is disabled; set CERAFLAW_ALLOW_PURGE=true to allow it",
                403,
            )
        rows = db.list_inspections(limit=2**31 - 1, include_demo=True, include_deleted=True)
        export_dir = image_dir.parent / "exports"
        export_dir.mkdir(parents=True, exist_ok=True)
        stamp = datetime.now(UTC).strftime("%Y%m%dT%H%M%SZ")
        export_path = export_dir / f"history-before-purge-{stamp}.csv"
        export_path.write_text(export_csv(rows), encoding="utf-8")
        db.clear()
        return jsonify({"exported": str(export_path), "deleted": len(rows)}), 200

    # ---- Legacy routes used by app versions before 1.0 --------------------

    @app.route("/", methods=["GET", "POST"])
    def legacy_root():
        if request.method == "POST" and request.form.get("start"):
            batch_id = request.form.get("batch_id", "unknown")
            tile_size = request.form.get("tile_size", "unknown")
            response, status = start(batch_id, tile_size, operator="legacy", require_operator=False)
            return response, 200 if status == 201 else status
        if request.method == "GET" and request.args.get("stop"):
            return stop()
        return error("Invalid request", 400)

    @app.get("/get_counts")
    def legacy_counts():
        return jsonify(active_worker.counts)

    # S7: created here, started by __main__ like the backup scheduler
    handoff_scheduler = HandoffScheduler(db, build_handoff, config.timezone, shifts)

    app.extensions["ceraflaw"] = {
        "backups": backups,
        "backup_scheduler": backup_scheduler,
        "handoff_scheduler": handoff_scheduler,
    }
    return app
