# Configuration

## Backend

Every setting is an optional environment variable read once at start
(`backend/ceraflaw/config.py`). Copy `backend/.env.example` as a reference, then
`export` the ones you need (the backend does not read `.env` files by itself; use your
shell, a service manager or `docker run -e`).

| Variable | Default | Meaning |
|---|---|---|
| `CERAFLAW_HOST` | `127.0.0.1` (`0.0.0.0` in Docker) | Interface the API listens on. Keep `127.0.0.1` unless the app runs on another machine on a trusted network. |
| `CERAFLAW_PORT` | `5000` | API port. |
| `CERAFLAW_CAMERA` | `0` | A camera index (`0`, `1`, ...) or a path/URL to a video file or stream (`rtsp://...`, `http://...`). |
| `CERAFLAW_MODEL_PATH` | `backend/models/model_n.pt` | YOLO weights. See the [model card](../ml/model-card.md). |
| `CERAFLAW_CLASSES_PATH` | `backend/models/classes.txt` | Class names, one per line, in model class ID order. |
| `CERAFLAW_DB_PATH` | `backend/data/ceraflaw.db` (`/data/ceraflaw.db` in Docker) | SQLite history file. |
| `CERAFLAW_CONFIDENCE` | `0.25` | Detection threshold, 0 to 1: detections below it are ignored. Raise to cut false positives, lower to catch more. |
| `CERAFLAW_REVIEW_CONF` | `0.40` | REVIEW from this confidence (non-crack defects below it do not affect the verdict). |
| `CERAFLAW_FAIL_CONF` | `0.60` | FAIL from this confidence. Must satisfy `CONFIDENCE <= REVIEW_CONF <= FAIL_CONF`; the backend refuses to start otherwise. |
| `CERAFLAW_CRACK_ALWAYS_FAILS` | `false` | `true` makes any crack FAIL whatever its confidence (strict plants). |
| `CERAFLAW_RUN_FAIL_DEFECTS` | `5` | A line run FAILs once this many defects are counted (interim rule until per-tile verdicts). |
| `CERAFLAW_MAX_UPLOAD_MB` | `20` | Largest accepted spot-check upload; bigger requests get `413`. |
| `CERAFLAW_STATION_NAME` | host name | Station name stored on every line run (CF-2505). |
| `CERAFLAW_TIMEZONE` | `UTC` | IANA time zone used to assign shift names and dates. |
| `CERAFLAW_SHIFTS` | `A=06:00-14:00,B=14:00-22:00,C=22:00-06:00` | Shift names and local times; overnight shifts belong to their start date. |
| `CERAFLAW_BATCH_PATTERN` | empty | Optional regex that a normalised batch ID must match (CF-2504). |
| `CERAFLAW_API_KEY` | empty | When set, every route except `/api/health` (including the legacy `/` and `/get_counts`) needs a matching `X-API-Key` header (CF-2509). Ten different wrong keys from one address within 60 s get `429` with `Retry-After` until the window passes (a missing key, or the same stale key repeated, is not counted). Use a long random value. |
| `CERAFLAW_ALLOW_PURGE` | `false` | `true` allows `DELETE /api/history`; it writes a CSV export first (CF-2508). |
| `CERAFLAW_CORS_ORIGINS` | empty | Comma-separated browser origins allowed by CORS. Empty allows only pages served from this machine (`http(s)://localhost`, `127.0.0.1`, `[::1]`, any port); `*` allows any site. Set it to the web build's origin when it is served from elsewhere. Desktop and mobile apps need no CORS. |
| `CERAFLAW_ALLOWED_HOSTS` | empty | Extra host names clients may put in the URL, comma-separated (for example `inspection-pc.local`). `localhost` and IP addresses always work; any other `Host` gets `403` (DNS-rebinding guard, on every bind including Docker). `*` turns the check off. |
| `CERAFLAW_ALERTS_ENABLED` | `true` | Turns the alert rules below on or off (CF-1902). |
| `CERAFLAW_BATCH_FAIL_RATE_PCT` | `20.0` | Alert when a batch's FAIL share reaches this percentage, once it has `CERAFLAW_BATCH_MIN_RECORDS` records. |
| `CERAFLAW_BATCH_MIN_RECORDS` | `5` | Records a batch needs before the fail-rate alert applies. |
| `CERAFLAW_LINE_DEFECT_LIMIT` | `5` | Alert when one line run counts this many defects. |
| `CERAFLAW_CRACK_ALERT` | `true` | Alert on every crack. |
| `CERAFLAW_BACKUP_ENABLED` | `true` | Nightly backups of the database and evidence images (CF-2308). `POST /api/backups` works either way. |
| `CERAFLAW_BACKUP_DIR` | `backups/` next to the database | Where backups are written. Point it at a second disk or a network share: a backup on the same disk does not survive a disk failure. |
| `CERAFLAW_BACKUP_TIME` | `02:00` | Local time (in `CERAFLAW_TIMEZONE`) of the nightly backup, `HH:MM`. A station that was off at that time backs up as soon as it starts. The backend refuses to start on a bad value. |
| `CERAFLAW_BACKUP_RETENTION_DAYS` | `30` | Backups older than this are deleted; the newest is always kept. |
| `CERAFLAW_LINE_X` | `512` | X position of the counting line in the 1024x768 frame. |
| `CERAFLAW_LINE_OFFSET` | `15` | How close (px) a defect centre must come to the line to be counted. Increase if fast conveyors cause misses. |
| `CERAFLAW_SHOW_WINDOW` | `0` | `1` opens an OpenCV preview window on the backend machine (Esc closes it and stops detection). |
| `CERAFLAW_LOG_LEVEL` | `INFO` | `DEBUG`, `INFO`, `WARNING` or `ERROR`. |

The five verdict values above are defaults. `PUT /api/settings/thresholds` changes them
at runtime (not during a line run); changed values are saved in the database and win
over the environment until `DELETE /api/settings/thresholds` resets them. See the
[API reference](../api/README.md#verdicts).

Fixed values: frames are processed at 1024x768; the tracker matches within 35 px and
keeps an object's ID through up to 3 missed frames; the live preview is encoded at most
15 times a second; counts of a running run are saved to the database every 5 seconds;
at most 4 MJPEG live views are served at once (more get `503` and poll frames instead);
a live camera or network stream may fail up to 25 reads in a row (about a second)
before the run ends as `INCOMPLETE` with "Camera stopped sending frames".

### Tuning the counting line

1. Run with `CERAFLAW_SHOW_WINDOW=1` or watch the app's live view.
2. The red vertical line is the counting line. Put it where tiles are fully in view and
   lighting is even, usually the middle of the frame.
3. If defects pass without being counted, increase `CERAFLAW_LINE_OFFSET` (for example
   to 25) or slow the conveyor. If one defect is counted twice, lower the conveyor speed
   relative to frame rate or use a lighter model for more frames per second.

## Desktop app

Set in **Settings** in the app and stored per user with shared_preferences:

| Setting | Default |
|---|---|
| Backend address | `http://127.0.0.1:5000` |
| Dark mode | Off |

Notes are stored in `notes.json` in the platform's application support folder.
