# Test strategy

## Goals

- Every pull request proves the backend logic, API contract and main app flows still
  work, without a camera, GPU, model download or display.
- Tests are fast enough to run before every commit (seconds, not minutes).

## Levels

| Level | Backend (pytest) | App (flutter_test) |
|---|---|---|
| Unit | `test_tracker.py` (ID assignment, forgetting), `test_detector.py` (class mapping, line counting, once-only counting, motion helper), `test_db.py` (insert, finish, list, clear) | `api_test.dart` (requests, JSON parsing, backend errors, offline backend) |
| Component | `test_worker.py` (thread lifecycle, video end, camera failure, error capture) with a fake capture and scripted predictor | Screen tests: `app_shell_test.dart`, `history_screen_test.dart`, `settings_and_notes_test.dart`, `accessibility_test.dart`, `design_audit_test.dart`, `sprint1_screens_test.dart` |
| Integration | `test_app.py` (every route through Flask's test client with an injected worker and in-memory database) | `inspection_flow_test.dart` (start, live counts, finish, history) against `FakeBackend` |
| End to end | Manual: run the backend on `tests/data/sample.mp4` and the app on a desktop | Manual, see checklist below |

## Test doubles

- **Backend**: `ScriptedPredictor` in `tests/conftest.py` returns preset detections per
  frame, so the counter is tested without YOLO. The worker takes a `capture_factory`
  so tests feed frames without OpenCV devices. `create_app` accepts a worker and a
  database.
- **App**: `FakeBackend` in `test/helpers.dart` implements the API with
  `http/testing.dart`'s `MockClient`. `pumpApp` wires settings, notes and the fake
  client into `CeraFlawApp`.

## Running

```bash
# backend
cd backend
pip install -r requirements.txt -r requirements-dev.txt
ruff check .
python -m pytest            # add -k name to run one test

# app
cd frontend
dart format lib test
flutter analyze
flutter test                # or flutter test test/api_test.dart
```

CI runs the same commands (`.github/workflows/backend.yml` and `frontend.yml`) on
every push and PR to `main` and `develop`.

## Rules

- A bug fix comes with a test that fails without the fix.
- A new endpoint comes with an API test and a client test.
- A new screen comes with a widget test for its main path and its error state.
- Never skip or delete a failing test to get CI green; fix the cause.
- Tests must not need a network, a camera or the real model.

## Coverage

Coverage is not enforced yet. Targets: 90% for `backend/ceraflaw` (excluding
`__main__.py` and `yolo_predictor`), 80% for `frontend/lib`. Measure with
`python -m pytest --cov=ceraflaw` (needs `pytest-cov`) and `flutter test --coverage`.

## Manual release checklist

Before tagging a release, on at least one desktop platform:

- [ ] Backend starts with `python -m ceraflaw` and `/api/health` answers.
- [ ] App shows Backend connected.
- [ ] With `CERAFLAW_CAMERA=tests/data/sample.mp4`, an inspection shows the live feed and counts rise.
- [ ] Finish and save returns home; the run appears in Production History with counts.
- [ ] Stopping the backend mid-run shows an error in the app, not a crash.
- [ ] Dark mode, backend address, notes and manual work.
- [ ] **More > Backups > Back up now** succeeds and **Verify** says OK.
- [ ] Restore that backup into a scratch folder (`CERAFLAW_DB_PATH=/tmp/restore-test/ceraflaw.db python -m ceraflaw.backup restore <file> --yes`), start the backend on it, and check the records appear in Production History (CF-2308).
