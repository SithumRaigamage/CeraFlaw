# Architecture overview

CeraFlaw is two programs in one repository:

- **Backend** (`backend/`, Python package `ceraflaw`): reads a camera or video, runs
  YOLO defect detection, tracks and counts defects, stores inspections in SQLite and
  serves a REST API.
- **Desktop app** (`frontend/`, Flutter): the operator interface. It only talks to
  the backend over HTTP.

## System context

```mermaid
flowchart LR
  inspector([Inspector]) -->|runs inspections| app
  supervisor([Supervisor]) -->|reviews history| app
  maintainer([Maintainer]) -->|installs, configures| backend
  camera[[Camera or video file / RTSP stream]] -->|frames| backend
  subgraph CeraFlaw
    app[Desktop app<br/>Flutter]
    backend[Backend service<br/>Python, Flask, YOLO]
    db[(SQLite<br/>ceraflaw.db)]
  end
  app <-->|HTTP JSON + JPEG| backend
  backend --> db
```

## Backend components

```mermaid
flowchart TB
  main["__main__.py<br/>waitress server, logging"] --> app
  config["config.py<br/>Config from CERAFLAW_* env"] --> app
  app["app.py<br/>create_app(): Flask routes, run state"] --> worker
  app --> db["db.py<br/>Database (SQLite, thread-safe)"]
  worker["worker.py<br/>DetectionWorker thread"] --> counter
  counter["detector.py<br/>DefectCounter"] --> tracker["tracker.py<br/>Tracker per defect type"]
  counter --> yolo["yolo_predictor()<br/>Ultralytics YOLO"]
```

| Module | Responsibility |
|---|---|
| `config.py` | Frozen `Config` dataclass. Every field reads a `CERAFLAW_*` variable with a default. Paths default to locations inside `backend/`. |
| `app.py` | `create_app(config, worker, db)` builds the Flask app. Holds the current run (inspection ID, batch, tile size). Worker and database can be injected, which is how tests run without a camera or model. |
| `worker.py` | `DetectionWorker` runs a daemon thread: open source, read frame, `process_frame`, publish JPEG. Loads the model lazily on first start. Exceptions are caught and stored in `error`. |
| `detector.py` | `DefectCounter` resizes to 1024x768, maps model class names to the three defect types, tracks each type separately and counts IDs whose centre is near the counting line. `yolo_predictor` wraps the model as a plain function, so tests pass a fake. |
| `tracker.py` | Centroid tracker: matches a box to an existing ID if its centre is within 35 px, otherwise assigns a new ID. Forgets IDs not seen in the frame. |
| `db.py` | One `inspections` table. A lock serialises access because Flask threads and the worker share one connection. |

## Inspection sequence

```mermaid
sequenceDiagram
  actor Op as Inspector
  participant App as Desktop app
  participant API as Flask API
  participant W as DetectionWorker
  participant DB as SQLite
  Op->>App: choose tile size, batch ID, Start
  App->>API: POST /api/detection/start
  API->>W: start() (loads model on first run)
  API->>DB: INSERT inspection (started_at)
  API-->>App: 201 status
  loop every 500 ms
    App->>API: GET /api/detection/status
    App->>API: GET /api/detection/frame
    API-->>App: counts + JPEG
  end
  W->>W: read frame, detect, track, count
  Op->>App: Finish and save (confirm)
  App->>API: POST /api/detection/stop
  API->>W: stop() (join thread)
  API->>DB: UPDATE ended_at, counts
  API-->>App: 200 final counts
```

## Frontend structure

```text
lib/main.dart               loads SettingsController, runs CeraFlawApp
lib/src/app.dart            MaterialApp, light/dark theme, rebuilds the API client when the URL changes
lib/src/app_scope.dart      InheritedWidget giving screens the API client, settings and notes
lib/src/api/                CeraFlawApi: typed HTTP client, 5 s timeout, ApiException
lib/src/models/             DetectionStatus, DefectCounts, Inspection, BatchView, Handoff, Note
lib/src/services/           SettingsController (shared_preferences), NotesRepository (JSON file)
lib/src/screens/            app shell, dashboard, inspect hub, detection, history, more, thresholds, notes, settings, manual, batch, handoff, deleted items
lib/src/widgets/            BackendStatus, StateMessage
```

Navigation is plain `Navigator` push/pop from the AppShell tabs and cards. The
Detection screen is pushed from the Live Line tab and blocks back navigation until the
run is finished. State is local to each screen; shared services come from `AppScope`,
which makes widget tests easy to set up with a fake `http.Client` (see
`test/helpers.dart`).

## Data ownership

| Data | Where | Owner |
|---|---|---|
| Inspection history | `CERAFLAW_DB_PATH` (default `backend/data/ceraflaw.db`) | Backend |
| Live counts and current run | Memory in the backend process | Backend |
| Backend URL, dark mode | shared_preferences on the operator's machine | App |
| Notes | `notes.json` in the app support directory | App |

## Key decisions

See the [decision records](adr/README.md).
