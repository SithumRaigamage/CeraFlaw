# Changelog

All notable changes to CeraFlaw are recorded here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project uses
[Semantic Versioning](https://semver.org/).

## [Unreleased]

### Added
- The desktop app contains the backend and starts and stops it by itself (CF-1007). No
  Python or terminal is needed. Stations that already run a backend keep using it.
- `python -m ceraflaw --managed DIR` runs the backend for a parent program: data in `DIR`,
  any free port, settings from `DIR/station.env`.

### Fixed
- The first photo or line run after a start no longer fails with "no answer within 5 s"
  while the model is loading.
- The backend no longer fails on Windows with "unknown timezone: 'UTC'".

### Security
- Every push and pull request is scanned for vulnerable Python and Dart packages, leaked
  secrets and insecure code (CF-2206). High-severity findings block merging; a weekly
  run catches advisories published later.

### Changed
- Raised minimum backend versions: Flask 3.1.3, Flask-Cors 6.0.5, Pillow 13,
  pillow-heif 1.9 and Ultralytics 8.4.249. Python 3.11 is still supported.

## [1.1.0] - 2026-12-22

### Summary
- **Sprint 1 closed (CF-2504 to CF-2509):** batch merge and per-record batch ID
  correction from the Batch view, **Mark as demo / production** in record detail, a
  Dashboard warning when the station clock is more than 5 minutes off, and handoffs
  saved at each shift end (`GET /api/handoffs`) with a **Saved at shift end** list.
- **Backups (CF-2308):** nightly zip backups of the database and evidence images, with
  list, create, download and verify through `/api/backups`, a Backups screen in the app,
  and an offline CLI restore that keeps the previous files.
- **Reliability:** a live camera that stops sending frames ends the run as INCOMPLETE
  instead of a finished run; at most 4 live views at once, so viewers cannot starve the API.
- **Security review (STRIDE):** API key on every route with brute-force lockout,
  local-only CORS by default (**upgrade note** under Security), DNS-rebinding guard, safer
  image decoding, Android LAN/backup settings and the macOS photo-picker entitlement.
- **ML tooling:** dataset split verification and freezing, class-imbalance warnings,
  balanced augmentation, and Core ML / LiteRT export with parity checks.
- **App and API polish:** alert filtering and paging, history CSV export filters,
  offline and LAN recovery flows.
- **Verified for this release:** backend ruff clean and 262 tests passing; frontend
  `dart format` clean, `flutter analyze` clean and 228 tests passing; real YOLO on
  `frontend/assets/marbletile.jpeg` returns PASS in 16.5 ms median (`model_n`), and a
  live run on the sample video counts 1 line/crack and ends as REVIEW.
- **Photo gate:** white and cream glazed tiles are no longer refused as "over-exposed";
  **Try Sample Tile** now returns a verdict (PASS, 18.2 ms through the real server).

### Added
- Handoff saved at shift end (CF-2506, rule S7): the backend saves each shift's handoff
  summary once the shift ends, even if nobody opened it, in the new `handoff_snapshots`
  table. `GET /api/handoffs` lists them and `GET /api/handoffs/{shift_date}/{shift}`
  returns one. The Handoff screen lists them under **Saved at shift end**; tapping one
  shows it read-only with the time it was saved.
- Batch view: **Merge into another batch** moves every record of a batch to another one,
  and the pencil icon on a record moves just that record (CF-2504, CF-2508, B5, B10).
  Both need a reason and a name and are logged.
- Record detail: **Mark as demo** / **Mark as production** for old rows (CF-2507, V23).
- Dashboard: warning when the station clock is more than 5 minutes ahead of or behind
  the device (CF-2505, S14).
- Backups (CF-2308, ADR 0013): the backend backs up the database and evidence images
  every night at `CERAFLAW_BACKUP_TIME` (default 02:00 station time), catches up after
  downtime, and keeps `CERAFLAW_BACKUP_RETENTION_DAYS` (default 30). `GET` and
  `POST /api/backups`, `GET /api/backups/{name}` (download) and
  `POST /api/backups/{name}/verify`. Restore with
  `python -m ceraflaw.backup restore FILE --yes` while the backend is stopped; nothing
  is deleted. New settings `CERAFLAW_BACKUP_ENABLED` and `CERAFLAW_BACKUP_DIR`.
- App: **More > Backups** shows the backup schedule, next run, kept backups and a red
  banner when the last backup failed; **Back up now** and **Verify** per backup, tested
  on phone (390x844) and desktop (1400x1000), offline and with a wrong API key.
- Sprint 1 backend and app essentials (CF-2502 and CF-2504 to CF-2509 done):
  - Photo quality gate returns `RETAKE` (blur, exposure, no tile or two tiles) and saves
    nothing; corrupt images get `400`; HEIC and EXIF rotation are supported; a supervisor
    can override a RETAKE with a reason (V25).
  - Verdict rules updated (RULE_VERSION `2026.12-2`): same-class split boxes merge at
    IoU 0.3 or containment (V20), the highest crack confidence is kept (V19), zero-frame
    runs are INCOMPLETE (V17), a run keeps its start thresholds (V16), and a REVIEW can be
    reopened with a logged reason (V21).
  - Normalised batch IDs, optional `CERAFLAW_BATCH_PATTERN`, `GET /api/batches/{id}`,
    batch merge with a correction log, tile-size mismatch warning, date-range history
    search (CF-2504).
  - Operator is required on start and spot-check; station, shift and shift date are
    stored on every record (`CERAFLAW_STATION_NAME`, `CERAFLAW_TIMEZONE`,
    `CERAFLAW_SHIFTS`) (CF-2505).
  - `GET /api/handoff`, note endpoints and running-run takeover (CF-2506).
  - Annotated spot-check JPEGs served by `GET /api/inspections/{id}/image`; demo rows
    excluded from KPIs, batches and exports unless `include_demo=true`; old rows can be
    marked demo (CF-2507).
  - Soft delete and 30-day restore, purge guarded by `CERAFLAW_ALLOW_PURGE` with an
    automatic CSV export, batch ID corrections with a log (CF-2508).
  - Optional `CERAFLAW_API_KEY` with `X-API-Key` on `/api/*` except `/api/health`
    (CF-2509).
  - App: operator name is required on Start, Photo Spot-Check and Live Line and saved
    in Settings; `RETAKE` results show the reason and save nothing; a tile-size
    mismatch asks for confirmation; INCOMPLETE saves show a clear message. API client,
    `FakeBackend` and widget tests updated. API spec and README cover the new routes.
  - App Sprint 1 screens: Batch view (disposition, verdict counts, groups and records),
    Shift handoff from the Dashboard (verdicts, defects, running runs with take over,
    open REVIEWs with age, incomplete runs, notes), spot-check evidence image and DEMO
    badge in History detail, delete with reason plus Deleted items with restore (Clear
    history removed from the app), and the Station API key field in Settings. History
    has a Show demo data toggle: demo rows are hidden by default and load only when it
    is on. Widget tests cover all five screens at phone and desktop sizes.
  - App UI audit at phone and desktop sizes: guided empty state and outlined fields in
    Photo Spot-Check, error cards on both Inspect tabs, a pinned Finish button and
    larger counts on Live Detection, larger Dashboard KPI values, a Retry action and
    48 dp Use buttons in More, and the inspection mode on phone History cards.
  - Settings layout audit: full-width fields in a 640 px centred column, Save buttons
    below each field with 56 dp glove targets, and a compact phone History title. Old
    legacy screens (`home_screen`, `start_screen`, `MenuTile`) are deleted.
  - App offline and LAN handling on iOS, Android, macOS and Web: error states on
    Dashboard, History, Batch, Handoff and Deleted items explain the likely cause
    (for example `127.0.0.1` on a phone means the phone itself) and offer Retry and
    Open Settings; the offline status pill opens a help sheet; Settings warns about
    unreachable addresses and reports whether the backend answered after Save. The
    API client now covers health, reopen, batch correction, demo marking, batch
    merge, alert rules and alerts, server notes and Clear history, matched in
    `FakeBackend`, with widget tests at 390x844 and 1400x1000.
  - Saved 28 phone and desktop UI previews in `docs/design/previews/`, generated by
    `frontend/tool/preview_screenshots_test.dart` from the real widget tree.
  - Station API key is now stored with OS secure storage (keychain / keystore) instead
    of plain preferences.
- ML tooling: `dataset_tools.py splits` checks the train/val/test split by tile (ratios,
  stratification, every class in every split, augmented copies kept out of val/test) and
  freezes the test split with SHA-256 checksums. `balance` now warns about class imbalance
  in every split and about small-box-heavy classes. `augment --balance` oversamples rare
  classes using repeat factors. New `scripts/export_model.py` plans and runs Core ML (iOS)
  and LiteRT (Android) exports and checks parity against the source model.
- One verdict engine, `backend/ceraflaw/verdict.py` (ADR 0010, CF-2501): spot-checks
  and line runs share the PASS / REVIEW / FAIL rules, overlapping boxes are merged, and
  every record stores its AI verdict, rule version, thresholds, model name and SHA-256.
- Run status (CF-2502): a started run is `running` with no verdict; a run cut short by a
  camera or model error, or by a backend restart, is `incomplete` with its counts so far
  (saved every 5 seconds). Existing unfinished rows are migrated to `incomplete`.
- REVIEW resolution (CF-2503, backend): `POST /api/inspections/{id}/resolve` confirms a
  REVIEW as PASS or FAIL with a reason and name; `GET /api/inspections/{id}`.
- Verdict thresholds at runtime: `GET`, `PUT` and `DELETE /api/settings/thresholds`,
  saved in a new `settings` table, plus `CERAFLAW_REVIEW_CONF`, `CERAFLAW_FAIL_CONF`,
  `CERAFLAW_CRACK_ALWAYS_FAILS`, `CERAFLAW_RUN_FAIL_DEFECTS` and `CERAFLAW_MAX_UPLOAD_MB`.
- Live run alert: `/api/detection/status` returns `live_verdict` and `alert: true` once
  the open run would FAIL.
- History filters and paging: `/api/history?verdict=&status=&batch_id=&limit=&offset=`.
- Dataset tooling in `backend/scripts/`: `dataset_tools.py validate` (label, image and
  split-leakage checks), `balance` (class balance and coverage against targets) and a
  rewritten `augment` with glare, blur, rotation, flip, brightness and copy-paste of
  real defects. Its default augmentations changed from bright/dim/blur/hflip.
- `scripts/evaluate_per_tile.py`: per-class AP50 and mAP50, per-tile recall with a 95%
  interval, false reject rate, a confidence sweep and the list of missed tiles.
  `benchmark_models.py --dataset` scores every model on one shared split.
- ML docs: a dataset collection and labelling plan to reach mAP50 0.80 and per-tile
  recall 0.95, an on-device export guide for Core ML and LiteRT, and ADR 0011 for the
  per-tile release gate (accepted). Models are now trained and evaluated at 1024 px,
  with 640 as the control; `evaluate_per_tile.py` and `benchmark_models.py` take
  `--imgsz` and `--frame-size`. Backlog story CF-1610 covers a higher-resolution
  station feed if 1024 px wins.
- MVP+ release scope (`docs/product/mvp-plus-scope.md`): backlog audit, verdict,
  shift-handoff and batch-traceability edge cases, and epic 25 (CF-2501 to CF-2509).
- ADR 0010: one verdict engine with RETAKE and INCOMPLETE states and configurable
  thresholds.
- Factory-floor UI pass: first-run onboarding on the Dashboard, a Verdict Mix bar,
  a sorted and tappable defect Pareto, a defect detail view for each detected region,
  an inspection detail view from History, and History empty/offline states with actions.
- App support for the verdict engine (CF-2502, CF-2503): a REVIEW queue in History
  ("Needs review" filter, Confirm PASS / Confirm FAIL with reason and name, AI verdict
  kept and shown), an Incomplete filter, a live verdict and FAIL alert on the line
  screen, the saved verdict after Finish, and a Verdict Thresholds screen under More.
- Accessibility tests that check 48 dp touch targets and WCAG AA contrast on every main
  tab, on phone and desktop, in light and dark themes.
- Claude Code project skills: `benchmark-model`, `audit-dataset`, `change-db-schema`,
  `check-adaptive-ui` and `security-check`.
- Shared Claude Code plugin config in `.claude/settings.json`: official Dart/Flutter
  skills, Anthropic document skills, and plugins for Python LSP, security guidance,
  code review, Playwright and FiftyOne.

### Changed
- The iOS app can reach a backend on the local network (local-network permission text
  and an HTTP exception for local hosts only).
- Splash screens and branded screens (CF-1711): Android (11 and older plus the 12+
  system splash), iOS and Web show the mark on brand navy at launch, and a matching
  in-app launch screen covers desktop and the hand-over. The Dashboard hero is now a
  navy brand card that greets the saved operator, with full-width glove buttons on
  phones and the mark on wide screens. More ends with an About card. Spot-Check stacks
  its three actions full width on phones, shows the mark in its empty state, and Spot-Check
  and More stay centred at 880 px on desktop.
- New app mark and theme (CF-1711): a cracked porcelain tile inside camera
  viewfinder brackets on steel navy replaces the old wordmark logo and the default Flutter
  launcher icons on Android, iOS, macOS, Windows and Web. All icons come from one
  generator (`frontend/tool/brand/generate_icons.py`). The app theme moves to steel navy
  with warm porcelain / kiln-dark surfaces, flat bordered app bars, 12 px rounded buttons
  and fields, and filled navigation surfaces. The mark shows in the navigation rail with
  the wordmark on wide screens and beside the Dashboard title on phones.
- The dashboard shows PASS, open REVIEW, FAIL and INCOMPLETE separately, with an
  Open Reviews KPI in place of Top Defect, and counts line runs in progress. History's
  Fail filter now shows only FAIL. INCOMPLETE and RUNNING have their own badge style.
- Verdict rules follow ADR 0010: a crack below 0.60 is REVIEW (was FAIL); a line run with
  1 to 4 defects is REVIEW (was FAIL on any defect); non-crack detections below 0.40 no
  longer change a spot-check verdict; severity uses the same 0.40 / 0.60 cut (was 0.65).
- `/api/analytics/summary`: `fail_count` counts FAIL only, with new `review_count`,
  `incomplete_count` and `running_count`; `pass_rate` is PASS / (PASS + FAIL).
- CSV export includes every row (was capped at 500) plus status, AI verdict, rule version
  and model.
- Backend hardening: start, stop, model switch and threshold changes are serialised so
  parallel requests cannot open two runs; spot-check inference is serialised and the
  model loads once; uploads over 20 MB get a JSON 413; every error, including 404, 405
  and unhandled exceptions, is JSON; the tracker keeps a defect's ID through up to 3
  missed frames and matches the nearest box, so one dropped detection no longer counts a
  defect twice; the live preview is JPEG-encoded at most 15 times a second and the MJPEG
  stream sends each frame once; live cameras keep a 1-frame buffer to avoid lag; the
  analytics summary is computed in SQL and file databases use WAL mode.
- Backend security audit (STRIDE): `OPTIONS` preflight requests are exempt from
  `CERAFLAW_API_KEY` so CORS works for web clients; model selection rejects names with
  path separators, `..` or NUL bytes; `decode_image_bytes` rejects payloads over the
  configured limit before decoding; a non-localhost bind with open CORS is logged.
  Android declares only `INTERNET` and uses the system picker for photos.
- `docs/api/openapi.yaml` now covers spot-check, models, analytics, export, settings and
  inspection routes.
- Business rules table updated to the ADR 0010 verdict rules; user stories now list
  Photo Spot-Check and the dashboard, and mark history filter and CSV export as Partial.
- Verdicts now show a distinct icon (check, warning, cross) and a plain-language
  instruction, with text colours that meet WCAG AA. Line/crack is violet and surface
  defects are blue, each with its own marker shape, so no class relies on colour alone.
- Primary inspection buttons are 56 dp tall for gloved use; the backend status pill is a
  48 dp target with a short label on phones; the More screen no longer overflows on phones.
- `CLAUDE.md` describes the mobile, desktop and web direction, work areas, and the
  schema, security and model-card docs that must stay in sync.

### Security
- The API key now protects every route but `/api/health`: the deprecated `/` and
  `/get_counts`, which start and stop runs, no longer bypass it. A key with non-ASCII
  characters is compared as UTF-8 bytes, so a wrong one is a `401`, not a `500`.
- Ten different wrong API keys from one address within 60 seconds lock that address out
  with `429` and `Retry-After` until the window passes. A missing key or one stale key
  repeated is not counted, so a single misconfigured tablet cannot lock out a whole
  site behind NAT. Wrong keys are logged without the key.
- CORS now defaults to pages served from the station itself (`localhost`, `127.0.0.1`,
  `[::1]`, any port) instead of every site. **Upgrade note:** a web build served from
  another machine needs its origin in `CERAFLAW_CORS_ORIGINS` (or `*`). Desktop and
  mobile apps are unaffected.
- Requests whose `Host` is a name other than `localhost`, an IP address or a name in
  the new `CERAFLAW_ALLOWED_HOSTS` get `403` (DNS-rebinding guard, also inside Docker).
  **Upgrade note:** if clients reach the station by host name (for example
  `inspection-pc.local`), list it in `CERAFLAW_ALLOWED_HOSTS`.
- An image Pillow refuses (decompression bomb, corrupt data) is no longer decoded by
  the OpenCV fallback, which could allocate several GB.
- Android release builds can reach the station over LAN HTTP (network security config,
  system CAs only) and keep the API key out of cloud backups (`allowBackup="false"`).
  The macOS sandbox gains read-only access to files the operator picks, which the photo
  picker needs. A test now pins the platform permission settings.

### Fixed
- Release: the Linux build installs `libsecret-1-dev`, which the secure storage plugin
  for the station API key needs.
- Spot-check photos of white or cream tiles are no longer refused as RETAKE "Photo is
  over-exposed (glare)" just for being bright: glare is now judged by clipped pixels
  (more than half the frame at 250+), and the average-brightness limit rose from 235 to
  250 so it only catches a washed-out frame (rule V1). The bundled sample tile (average
  240, 8 % clipped) was refused before, so **Try Sample Tile** never showed a verdict.
- A live camera or network stream that stops sending frames no longer ends the run as if
  it had finished: short drops are retried, and 25 failed reads in a row end the run as
  `INCOMPLETE` with "Camera stopped sending frames" (rule V12). Network streams
  (`rtsp://`, `http://`) now also keep only the newest frame, like USB cameras.
- At most 4 MJPEG live views are served at once (more get `503`), so open viewers can no
  longer use up the server's threads and block start, stop and status.
- `docs/api/openapi.yaml` declared `/api/inspections/{id}` twice, which made the file
  invalid; GET and DELETE are now one path.
- A handoff test depended on the day it ran.
- Handoff: an open REVIEW's age in shifts is counted from the start of its own shift,
  not from when the row was saved, so older REVIEWs no longer show an age of 0 (S10).
- Sharp phone photos of plain tiles no longer come back RETAKE ("Photo is blurred"). The
  blur limit was tuned on small, busy test images; it is now calibrated on real 1600 px
  phone photos (minimum 10, measured at up to 2400 px), and the one-tile check runs on a
  640 px copy so tiles that run off the frame are still found. Blurred photos are still
  rejected.

## [1.0.0]

### Added
- Backend packaged as the `ceraflaw` Python service (`python -m ceraflaw`) with a
  REST API: health, start/stop/status, live frame and stream, production history.
- SQLite storage for inspection history.
- Configuration through `CERAFLAW_*` environment variables (camera or video source,
  model, port, database path, counting line).
- Live annotated camera view in the desktop app.
- Tile size selection and batch ID validation on the Start screen.
- Backend address setting and connection indicator in the app.
- App-wide dark mode.
- Dockerfile for the backend, and a tagged-release workflow that builds macOS,
  Windows and Linux desktop apps.
- CI for backend (ruff, pytest) and frontend (format, analyze, test) on `main` and
  `develop`; Dependabot; PR and issue templates.
- Full documentation set in `docs/`: product vision, personas, user stories with
  acceptance criteria, requirements, roadmap, architecture overview with diagrams,
  tech stack, decision records, OpenAPI spec, database, model card, test strategy,
  configuration, deployment, troubleshooting and release process.
- `SECURITY.md`, `CODE_OF_CONDUCT.md`, `CODEOWNERS` and a fuller contributing guide.
- Docs CI: markdown lint, OpenAPI validation and link checking.
- MIT `LICENSE`.
- 2.0 product plan: recommendations for a mobile-first product, a better dataset,
  UI redesign and new features, a 121-story backlog, new personas, and ADR 0009
  (accepted hybrid mobile architecture).
- Claude Code setup: `CLAUDE.md` files, shared settings, a format hook, project
  skills and a reviewer agent.

### Changed
- The macOS app now needs macOS 12.0 or later (was 10.14): Flutter plugins come
  from Swift Package Manager instead of CocoaPods.
- CI runs from a single `CI` workflow that only runs the backend and frontend jobs
  when their folders change. Its `CI passed` job is the required check for `main`
  and `develop`.
- Backend CI also checks `ruff format`.

### Fixed
- Surface defects and line/cracks were only counted when an edge chip was in the
  same frame.
- Tracker computed box centres from the wrong coordinates.
- Run history was lost when the video source ended on its own.
- `StartScreen` imported `detectionScreen.dart`, which broke builds on Linux.
- Manual, notes and history read from the current working directory, so they broke
  in a packaged app.
- Backend tests aborted on machines without a display.

### Removed
- Subprocess-based Flask server, standalone frame-extraction scripts, unused
  XAMPP/PHP database code and unused assets.
- Stale `backend/__pycache__` files that were still tracked.
