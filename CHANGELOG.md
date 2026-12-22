# Changelog

All notable changes to CeraFlaw are recorded here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project uses
[Semantic Versioning](https://semver.org/).

## [Unreleased]

### Added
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
