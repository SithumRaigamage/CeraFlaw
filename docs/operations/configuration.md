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
| `CERAFLAW_CONFIDENCE` | `0.25` | Minimum detection confidence, 0 to 1. Raise to cut false positives, lower to catch more. |
| `CERAFLAW_LINE_X` | `512` | X position of the counting line in the 1024x768 frame. |
| `CERAFLAW_LINE_OFFSET` | `15` | How close (px) a defect centre must come to the line to be counted. Increase if fast conveyors cause misses. |
| `CERAFLAW_SHOW_WINDOW` | `0` | `1` opens an OpenCV preview window on the backend machine (Esc closes it and stops detection). |
| `CERAFLAW_LOG_LEVEL` | `INFO` | `DEBUG`, `INFO`, `WARNING` or `ERROR`. |

Fixed values: frames are processed at 1024x768; the tracker matches within 35 px.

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
