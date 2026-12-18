# Changelog

All notable changes to CeraFlaw are recorded here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project uses
[Semantic Versioning](https://semver.org/).

## [Unreleased]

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
