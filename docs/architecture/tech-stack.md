# Tech stack

Versions are the minimums declared in `backend/requirements.txt` and
`frontend/pubspec.yaml`; CI runs the latest versions that satisfy them.

## Backend

| Technology | Version | Role | Why |
|---|---|---|---|
| Python | 3.11+ (CI and Docker use 3.11) | Language | The ML ecosystem (PyTorch, Ultralytics, OpenCV) is Python-first. |
| Ultralytics YOLO | `ultralytics>=8.2` | Object detection (YOLOv8 weights) | Accurate real-time detector with a simple API, easy training and export. Small variants run on CPU. |
| PyTorch | Pulled in by Ultralytics (CPU wheels in CI and Docker) | Inference runtime | Required by Ultralytics. CPU wheels keep images small; a GPU build can be installed for speed. |
| OpenCV | `opencv-python>=4.9` | Camera and video capture, resizing, drawing, JPEG encoding | Standard, cross-platform, reads USB cameras, files and RTSP. |
| NumPy | `>=1.26` | Frame arrays | Required by OpenCV and Ultralytics. |
| Flask | `>=3.0,<4` | HTTP API | Small, well known, enough for a handful of endpoints. See [ADR 0003](adr/0003-flask-rest-api.md). |
| Flask-CORS | `>=4.0` | CORS headers | Allows a web build of the app to call the API. |
| Waitress | `>=3.0` | Production WSGI server | Pure Python and works on Windows, unlike Gunicorn. 8 threads so streaming and polling don't block each other. |
| SQLite | Python standard library | Inspection history | Zero setup, one file, plenty for one station. See [ADR 0004](adr/0004-sqlite-storage.md). |
| pytest | `>=8` | Tests | Standard Python test runner. |
| Ruff | `>=0.6` | Lint (and format) | Fast; replaces flake8, isort and pyupgrade. Config in `backend/ruff.toml`. |

## Desktop app

| Technology | Version | Role | Why |
|---|---|---|---|
| Flutter | Stable channel (3.47+) | UI framework | One codebase for macOS, Windows and Linux desktop. See [ADR 0005](adr/0005-flutter-desktop.md). |
| Dart | SDK `>=3.5.0 <4.0.0` | Language | Flutter's language. |
| material_ui | `^1.14.0` | Material widgets | Material moved out of the Flutter SDK into this package; `package:flutter/material.dart` is deprecated on current stable. |
| http | `^1.2.0` | REST client | Simple, and `http.Client` is easy to fake in tests. |
| shared_preferences | `^2.2.0` | Settings storage | Standard key-value store on every platform. |
| path_provider | `^2.1.0` | App support folder for notes | Correct per-platform location in packaged apps. |
| flutter_markdown_plus | `^1.0.0` | Renders the in-app manual | Maintained fork of flutter_markdown. |
| intl | `^0.20.0` | Date formatting | Standard. |
| flutter_lints | `^6.0.0` | Lint rules | Official recommended set. |

## Tooling and delivery

| Tool | Role |
|---|---|
| GitHub Actions | CI: `backend.yml` (ruff, pytest), `frontend.yml` (format, analyze, test), `docker.yml` (image build on PRs), `security.yml` (dependency, secret and CodeQL scans), `package.yml` (desktop apps with the bundled backend, tested on each system), `release.yml` (desktop builds and GitHub release on `v*` tags), `docs.yml` (markdown lint and link check) |
| Docker | Backend image: `python:3.11-slim`, CPU PyTorch, health check on `/api/health` |
| Dependabot | Weekly updates for pip, pub and GitHub Actions |
| Git LFS (planned) | Model weights (`*.pt`) |
| Claude Code | AI pair programming; project setup in `CLAUDE.md` and `.claude/` |
