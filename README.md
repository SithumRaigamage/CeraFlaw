# CeraFlaw

[![CI](https://github.com/SithumRaigamage/CeraFlaw/actions/workflows/ci.yml/badge.svg?branch=develop)](https://github.com/SithumRaigamage/CeraFlaw/actions/workflows/ci.yml)
[![Website](https://img.shields.io/badge/website-CeraFlaw-24466E)](https://sithumraigamage.github.io/CeraFlaw-Website/)

AI visual inspection for ceramic tiles. A camera watches tiles pass a counting
line, a YOLO model detects **edge chipping**, **surface defects** and
**line/cracks**, and each defect is counted once per batch. Operators run
inspections and review production history from a desktop app.

Website: <https://sithumraigamage.github.io/CeraFlaw-Website/>. The marketing site's
source is the sibling repository `../CeraFlaw-Website`
([SithumRaigamage/CeraFlaw-Website](https://github.com/SithumRaigamage/CeraFlaw-Website)).

## How it works

```text
 camera / video ──► backend (Python)                       desktop app (Flutter)
                    ├─ YOLO model ─► tracker ─► line counter      │
                    ├─ SQLite history                             │
                    └─ REST API  ◄──────────── HTTP ──────────────┘
```

- **`backend/`**: the `ceraflaw` Python package. It reads the camera in a
  background thread, runs detection, tracks each defect so it's only counted once,
  and serves a REST API.
- **`frontend/`**: the Flutter desktop app for macOS, Windows and Linux. You start
  an inspection with a batch ID and tile size, watch the live annotated feed and
  counts, then finish to save the run to history.

## Quick start

### One-command demo (recommended)

Starts the Python backend with the built-in sample conveyor video and launches
the Flutter app:

```bash
make setup    # first time only: creates .venv and runs flutter pub get
make demo     # starts backend + macOS app (or ./scripts/dev.sh ios / chrome)
```

### 1. Backend

Needs Python 3.11 or later.

```bash
cd backend
python -m venv .venv && source .venv/bin/activate   # Windows: .venv\Scripts\activate
pip install -r requirements.txt -r requirements-dev.txt
CERAFLAW_CAMERA=tests/data/sample.mp4 CERAFLAW_HOST=0.0.0.0 python -m ceraflaw
```

The API is then at `http://127.0.0.1:5000`. Check it with
`curl http://127.0.0.1:5000/api/health`.

### 2. Mobile, Desktop & Web app

Needs the Flutter stable SDK. Supports **iOS, Android, macOS, Windows, Linux, and Web**.

```bash
cd frontend
flutter pub get
flutter run -d macos        # or ios / android / chrome / windows / linux
```

To connect a physical phone on the same Wi-Fi, set the backend URL in **More → Settings**
to `http://<your-computer-lan-ip>:5000`.

### Docker (backend only)

```bash
docker build -t ceraflaw-backend backend
docker run -p 5000:5000 -v ceraflaw-data:/data \
  -e CERAFLAW_CAMERA=rtsp://camera.local/stream ceraflaw-backend
```

Docker on macOS and Windows can't reach a USB camera. Use a network stream or a
video file there, or run the backend natively.

## Configuration

All backend settings are optional environment variables. See
[`backend/.env.example`](backend/.env.example).

| Variable | Default | Purpose |
|---|---|---|
| `CERAFLAW_CAMERA` | `0` | Camera index, or a path or URL to a video or stream |
| `CERAFLAW_MODEL_PATH` | `models/model_n.pt` | YOLO weights |
| `CERAFLAW_PORT` | `5000` | API port |
| `CERAFLAW_DB_PATH` | `data/ceraflaw.db` | Inspection history database |
| `CERAFLAW_CONFIDENCE` | `0.25` | Minimum detection confidence |
| `CERAFLAW_REVIEW_CONF` / `CERAFLAW_FAIL_CONF` | `0.40` / `0.60` | REVIEW and FAIL confidence thresholds (ADR 0010) |
| `CERAFLAW_CRACK_ALWAYS_FAILS` | `false` | Any crack is FAIL |
| `CERAFLAW_RUN_FAIL_DEFECTS` | `5` | Counted defects at which a line run FAILs |
| `CERAFLAW_MAX_UPLOAD_MB` | `20` | Largest spot-check upload |
| `CERAFLAW_API_KEY` | empty | When set, every route but `/api/health` needs the `X-API-Key` header; enter the same key in the app's Settings |
| `CERAFLAW_CORS_ORIGINS` | empty | Browser origins allowed to call the API; empty means pages served from this machine, `*` any site |
| `CERAFLAW_ALLOWED_HOSTS` | empty | Host names clients may use besides `localhost` and IP addresses (e.g. `inspection-pc.local`); `*` turns the check off |
| `CERAFLAW_LINE_X` / `CERAFLAW_LINE_OFFSET` | `512` / `15` | Counting line position and tolerance (px, on a 1024x768 frame) |
| `CERAFLAW_SHOW_WINDOW` | `0` | `1` opens an OpenCV preview window |
| `CERAFLAW_BACKUP_ENABLED` | `1` | `0` turns off the nightly backup schedule (manual backups through the API still work) |
| `CERAFLAW_BACKUP_DIR` / `CERAFLAW_BACKUP_TIME` / `CERAFLAW_BACKUP_RETENTION_DAYS` | `data/backups` / `02:00` / `30` | Nightly backups (CF-2308); use a second disk or share |

The app's backend address is set in **Settings** inside the app.

## API

| Method | Path | Description |
|---|---|---|
| GET | `/api/health` | Liveness, version, and active model |
| POST | `/api/inspect/image` | Instant photo spot-check with verdict, bboxes, and annotated JPEG |
| POST | `/api/detection/start` | Body `{"batch_id": "...", "tile_size": "60x60", "source": "demo"}` |
| POST | `/api/detection/stop` | Stops detection and saves the run to history |
| GET | `/api/detection/status` | Running flag, batch, live counts, active model, last error |
| GET | `/api/detection/frame` | Latest annotated frame (JPEG) |
| GET | `/api/detection/stream` | Live MJPEG stream |
| GET | `/api/analytics/summary` | KPI summary, pass rate, and defect distribution |
| GET / POST | `/api/models` / `/api/models/select` | List or hot-swap YOLO weights |
| GET / DELETE | `/api/history` | List or clear saved inspections |
| GET | `/api/history/export` | Download production history as CSV |
| GET / POST | `/api/backups` | List backups and the schedule, or make one now |
| GET / POST | `/api/backups/{name}` / `.../verify` | Download or verify a backup |

## Models

Weights live in `backend/models/`. `model_n.pt` (YOLOv8n) is the default. The
others (`model_s`, `model_m`, `model_2dn`, `withoutbg`) are alternatives you can
select with `CERAFLAW_MODEL_PATH`. Class names are in `models/classes.txt`.

## Documentation

Full documentation (product, user stories, architecture, API, operations) is in
[`docs/`](docs/README.md). Working with Claude Code? See
[docs/claude-code.md](docs/claude-code.md).

## Development

- Branching, commit style and local checks are in [CONTRIBUTING.md](CONTRIBUTING.md).
- Changes are recorded in [CHANGELOG.md](CHANGELOG.md).
- Releases: merge `develop` into `main`, then tag `vX.Y.Z`. The release workflow
  builds the desktop apps for all three platforms plus a backend archive, and
  publishes a GitHub release using the notes from the changelog.

```bash
# backend
cd backend && pip install -r requirements-dev.txt && ruff check . && python -m pytest
# frontend
cd frontend && dart format lib test && flutter analyze && flutter test
```

The end-user manual is at [`frontend/assets/manual.md`](frontend/assets/manual.md),
and you can also open it from the app.

## License

CeraFlaw is open source under the [GNU Affero General Public License v3.0](LICENSE).
If you let people use a modified version over a network, you must offer them its source.
Versions up to 1.1.0 were released under MIT; see [NOTICE](NOTICE) and
[ADR 0014](docs/architecture/adr/0014-agpl-licence.md).
