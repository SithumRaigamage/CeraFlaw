# Changelog

All notable changes to CeraFlaw are recorded here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project uses
[Semantic Versioning](https://semver.org/).

## [Unreleased]

### Added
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
- Accessibility tests that check 48 dp touch targets and WCAG AA contrast on every main
  tab, on phone and desktop, in light and dark themes.
- Claude Code project skills: `benchmark-model`, `audit-dataset`, `change-db-schema`,
  `check-adaptive-ui` and `security-check`.
- Shared Claude Code plugin config in `.claude/settings.json`: official Dart/Flutter
  skills, Anthropic document skills, and plugins for Python LSP, security guidance,
  code review, Playwright and FiftyOne.

### Changed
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
