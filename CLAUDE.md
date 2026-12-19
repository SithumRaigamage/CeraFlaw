# CeraFlaw

AI visual inspection for ceramic tiles. A Python backend reads a camera, runs a YOLO
model (YOLOv8 today; YOLO11/YOLO26 upgrade gated on mAP50 >= 0.80) that finds edge
chipping, surface defects and line/cracks, counts each defect once as it crosses a line,
stores runs in SQLite and serves a REST API. A Flutter app lets operators run inspections
and review history. It ships on macOS, Windows and Linux and is becoming mobile-first
(iOS, Android) plus Web, with two modes: Photo Spot-Check and Live Line Station.

## Repo map

```text
backend/            Python package `ceraflaw` (Flask API, worker thread, YOLO, SQLite) -> see backend/CLAUDE.md
frontend/           Flutter app (desktop now; iOS, Android, Web in progress) -> see frontend/CLAUDE.md
docs/               All project docs, indexed in docs/README.md
  product/          vision, personas, user-stories.md (CF-xxx IDs), requirements, roadmap
  architecture/     overview (Mermaid diagrams), tech-stack, adr/
  api/openapi.yaml  API contract (hand-maintained, must match backend/ceraflaw/app.py)
  data/database.md  SQLite schema and lifecycle
  ml/model-card.md  model metrics, dataset, limits
.github/workflows/  backend.yml, frontend.yml, docker.yml, docs.yml, release.yml
.claude/            settings (permissions, hook, plugins), project skills, reviewer agent
```

## Commands

```bash
# backend (from backend/)
pip install -r requirements.txt -r requirements-dev.txt
python -m ceraflaw                                   # API on http://127.0.0.1:5000
CERAFLAW_CAMERA=tests/data/sample.mp4 python -m ceraflaw   # no camera needed
ruff check . && python -m pytest

# app (from frontend/)
flutter pub get
flutter run -d macos                                 # or -d chrome, an iOS/Android device
dart format lib test && flutter analyze && flutter test

# docs (from repo root)
npx markdownlint-cli2 "**/*.md"
```

## Rules

- Branch off `develop` (`feature/`, `fix/`, `chore/`, `docs/`), PR into `develop`. Never commit to `main` or `develop` directly. Releases are develop -> main PR plus a `vX.Y.Z` tag.
- Conventional Commits: `feat(backend): ...`, `fix(app): ...`, `docs: ...`.
- Every behaviour change needs a test. Never skip or delete a failing test to get green.
- Keep docs in sync in the same change:
  - API route change -> `docs/api/openapi.yaml`, `docs/api/README.md`, Dart client, `FakeBackend`.
  - Schema change in `db.py` -> guarded migration, upgrade test, `docs/data/database.md`.
  - Auth, input handling, network exposure or secrets -> `docs/architecture/security-architecture.md`.
  - Model or dataset change -> `docs/ml/model-card.md` with re-measured metrics.
  - New config variable -> `Config`, `backend/.env.example`, `docs/operations/configuration.md`, README table.
  - Feature done or added -> status in `docs/product/user-stories.md` (summary table and story).
  - User-visible change -> `CHANGELOG.md` under `[Unreleased]`.
  - Significant design choice -> new ADR in `docs/architecture/adr/`.
- UI changes must pass `dart format`, `flutter analyze` and `flutter test`, with the changed screens tested at 390x844 and 1400x1000. Use `AppTheme` tokens and `AppShell` layout, not hard-coded colours or breakpoints.
- Versions live in `backend/ceraflaw/__init__.py`, `frontend/pubspec.yaml` and `CHANGELOG.md`; keep them equal.

## Gotchas

- Flutter: import `package:material_ui/material_ui.dart`. `package:flutter/material.dart` is deprecated on the stable channel this project uses.
- Model weights (`backend/models/*.pt`) are large binaries; don't rewrite or re-save them. If a `.pt` file is ~130 bytes it is a Git LFS pointer: run `git lfs pull`.
- `model_2dn.pt` and `withoutbg.pt` are 2-class models (no line/crack). Class names come from `models/classes.txt` by class ID.
- Tests must not need a camera, the real model, network or a display. Use the fakes in `backend/tests/conftest.py` and `frontend/test/helpers.dart`.
- The legacy routes `/` and `/get_counts` in `app.py` are deprecated but kept for pre-1.0 clients; don't remove them before 2.0.
- Counting-line coordinates are in the 1024x768 resized frame, not camera resolution.

## Work areas

| Area | Owns | Check with |
|---|---|---|
| Backend & ML | `backend/ceraflaw/`, `db.py`, `detector.py`, `backend/scripts/` | `ruff check . && python -m pytest` |
| Mobile & Desktop UI | `frontend/lib/` (`AppTheme`, `AppShell`) | `/check-adaptive-ui` |
| Docs, Security & QA | `docs/api/README.md`, `docs/data/database.md`, `docs/architecture/security-architecture.md`, `CHANGELOG.md` | `/update-docs`, `/security-check` |

## Skills and plugins

Project skills (`.claude/skills/`): `run-app`, `add-api-endpoint`, `add-defect-class`,
`change-db-schema`, `benchmark-model`, `audit-dataset`, `check-adaptive-ui`,
`security-check`, `write-user-story`, `update-docs`, `release` (manual only). Use the
`reviewer` subagent before opening a PR.

Plugins enabled in `.claude/settings.json` (install steps in `docs/claude-code.md`):
`dart-flutter` (official Flutter/Dart skills and Dart MCP server), `document-skills`
(PDF/XLSX/DOCX reports), `pyright-lsp`, `security-guidance`, `code-review`,
`pr-review-toolkit`, `claude-md-management`, `frontend-design`, `playwright` (web UI
checks), `fiftyone` (dataset and model analysis), `skill-creator`.
