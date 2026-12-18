---
name: run-app
description: Start the CeraFlaw backend and the Flutter desktop app together and confirm they talk to each other. Use when asked to run, start, launch or try the app, or to check a change end to end.
---

# Run CeraFlaw locally

1. **Backend** (background process, from `backend/`):
   - If `.venv` exists, use `.venv/bin/python` (Windows: `.venv\Scripts\python.exe`); otherwise `python3`.
   - If `import flask, ultralytics` fails, run `pip install -r requirements.txt -r requirements-dev.txt` first.
   - Start it. With no camera, or when the user didn't ask for the real camera, use the sample clip:
     `CERAFLAW_CAMERA=tests/data/sample.mp4 python -m ceraflaw`
   - Wait until `curl -s http://127.0.0.1:5000/api/health` returns `{"status": "ok", ...}` (retry for up to 30 s). If it fails, read the backend output and stop.
2. **Smoke-test the API** (optional, when checking a backend change):

   ```bash
   curl -s -X POST http://127.0.0.1:5000/api/detection/start -H 'Content-Type: application/json' -d '{"batch_id":"SMOKE-1","tile_size":"60x60"}'
   sleep 5; curl -s http://127.0.0.1:5000/api/detection/status
   curl -s -X POST http://127.0.0.1:5000/api/detection/stop
   curl -s http://127.0.0.1:5000/api/history | head -c 400
   ```

   The first start loads the model and can take 10 to 20 s.
3. **App** (from `frontend/`): `flutter pub get`, then `flutter run -d <macos|windows|linux>` matching the host OS. On a machine without a desktop session, skip this and say so.
4. Report: backend URL and version, whether counts rose on the sample clip, and whether the app showed **Backend connected**.
5. Stop only the processes you started when finished.
