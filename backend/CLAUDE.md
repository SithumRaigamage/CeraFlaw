# Backend (`ceraflaw` package)

Python 3.11+, Flask 3 served by Waitress, Ultralytics YOLO, OpenCV, SQLite.

## Module map

| File | What it does |
|---|---|
| `ceraflaw/__main__.py` | Entry point: builds `Config`, logging, serves `create_app` with Waitress (8 threads). |
| `ceraflaw/managed.py` | `--managed DIR` mode for the desktop app (ADR 0015): free port, JSON lines on stdout, file lock, stops when stdin closes. Bundled with `packaging/` (PyInstaller spec, `smoke_test.py`). |
| `ceraflaw/config.py` | Frozen `Config` dataclass; each field reads `CERAFLAW_<NAME>`. Add new settings here only. |
| `ceraflaw/app.py` | `create_app(config, worker=None, db=None)`. All routes. Run state in a `state` dict guarded by `run_lock`; inference under `predict_lock`; thresholds in a `ThresholdStore`. Errors via `error(message, status)` -> `{"error": ...}`, plus global JSON handlers. |
| `ceraflaw/worker.py` | `DetectionWorker`: daemon thread, lazy model load on first `start()`, catches exceptions into `.error`, publishes count snapshots and a rate-limited JPEG under a lock, `on_progress` checkpoint callback. |
| `ceraflaw/detector.py` | `DefectCounter.process_frame`: resize to 1024x768, map class names via `DEFECT_TYPES`, per-type `Tracker`, count near `line_x`. `yolo_predictor` wraps YOLO (lazy import). |
| `ceraflaw/verdict.py` | The only place verdicts are computed (ADR 0010): `Thresholds`, `spot_check_verdict`, `line_run_verdict`, `merge_overlaps`, `severity`. Changing a rule means bumping `RULE_VERSION` and a row in `tests/test_verdict.py`. |
| `ceraflaw/tracker.py` | Nearest-centroid tracker, 35 px match distance, keeps IDs through 3 missed frames. |
| `ceraflaw/backup.py` | CF-2308 / ADR 0013: `BackupManager` (zip of `Database.backup_to` copy + images + SHA-256 manifest, retention), `BackupScheduler` (nightly, catches up), `verify_archive`, offline `restore_archive`, CLI `python -m ceraflaw.backup`. Started by `__main__`, never by `create_app`. |
| `ceraflaw/handoff.py` | CF-2506 rule S7: `HandoffScheduler` saves the last ended shift's handoff into `handoff_snapshots` once. Started by `__main__`, never by `create_app`. |
| `ceraflaw/db.py` | `Database`: `inspections` and `settings` tables, one connection, `threading.Lock`, column-guarded migrations, marks `running` rows `incomplete` on open. |

## Conventions

- `from __future__ import annotations` at the top of every module; type hints on public functions.
- Ruff rules E, F, W, I, B, UP; line length 100 (`ruff.toml`). Run `ruff check .` and `ruff format` on changed files.
- Log with `logging.getLogger(__name__)`; never `print`.
- Don't import `ultralytics` at module level; it is slow and tests must not load it.
- Counts dict keys are `edge_chipping_count`, `surface_defect_count`, `line_crack_count` everywhere (API, DB, app). Adding a defect type touches all three; use the `add-defect-class` skill.
- Timestamps are UTC ISO 8601 with seconds (`datetime.now(UTC).isoformat(timespec="seconds")`).

## Testing

- `python -m pytest` from `backend/`. Fixtures in `tests/conftest.py`: `ScriptedPredictor` (preset detections per frame), `make_counter`, `blank_frame`, in-memory `db`, a fake worker and Flask `client`.
- API tests go in `tests/test_app.py` using the injected fake worker; never start a real camera.
- `tests/data/sample.mp4` is a short clip for worker tests and manual runs.
- CI installs CPU-only PyTorch first and sets `QT_QPA_PLATFORM=offscreen`.
