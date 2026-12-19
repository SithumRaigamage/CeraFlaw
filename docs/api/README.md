# API reference

The backend serves JSON over HTTP at `http://127.0.0.1:5000` by default. The
machine-readable contract is [`openapi.yaml`](openapi.yaml) (OpenAPI 3.1); paste it
into [editor.swagger.io](https://editor.swagger.io) or any OpenAPI viewer to browse it.

There is no authentication. Keep the default `CERAFLAW_HOST=127.0.0.1` unless the
network is trusted.

## Endpoints

| Method | Path | Success | Errors |
|---|---|---|---|
| GET | `/api/health` | 200 `{"status": "ok", "version": "1.0.0", "active_model": "model_n.pt"}` | |
| POST | `/api/inspect/image` | 200 SpotCheckResult (verdict, counts, detections, thresholds, rule version, annotated JPEG) | 400 invalid image, 413 over `CERAFLAW_MAX_UPLOAD_MB`, 500 inference error |
| POST | `/api/detection/start` | 201 Status (optional `"source": "demo"`) | 400 missing fields, 409 already running, 500 camera or model failed to start |
| POST | `/api/detection/stop` | 200 Status with final counts and `verdict` (`INCOMPLETE` if the worker failed) | 409 not running |
| GET | `/api/detection/status` | 200 Status with `live_verdict` and `alert` | |
| GET | `/api/detection/frame` | 200 JPEG | 404 no frame yet |
| GET | `/api/detection/stream` | 200 MJPEG stream | |
| GET | `/api/analytics/summary` | 200 KPI summary: PASS, open REVIEW, FAIL, INCOMPLETE, running; pass rate = PASS / (PASS + FAIL) | |
| GET | `/api/models` | 200 list of available `.pt` weights | |
| POST | `/api/models/select` | 200 `{"active_model": "..."}` | 400 missing model, 404 not found, 409 running |
| GET | `/api/settings/thresholds` | 200 Thresholds | |
| PUT | `/api/settings/thresholds` | 200 Thresholds (partial update, saved across restarts) | 400 invalid value, 409 run in progress |
| DELETE | `/api/settings/thresholds` | 200 Thresholds reset to `CERAFLAW_*` values | 409 run in progress |
| GET | `/api/history` | 200 list of Inspection; query `verdict`, `status`, `batch_id`, `limit` (1-1000, default 500), `offset` | 400 invalid filter |
| GET | `/api/inspections/{id}` | 200 Inspection | 404 |
| POST | `/api/inspections/{id}/resolve` | 200 Inspection with `final_verdict` set | 400 missing or invalid field, 404, 409 not an open REVIEW |
| GET | `/api/history/export` | 200 `text/csv` attachment | |
| DELETE | `/api/history` | 204 | |
| POST | `/` (form `start=1`) | 200 Status | Deprecated |
| GET | `/?stop=1` | 200 Status | Deprecated |
| GET | `/get_counts` | 200 Counts | Deprecated |

Errors always have the shape `{"error": "<message>"}`, also for unknown routes (404),
wrong methods (405), oversized uploads (413) and unexpected server errors (500, logged
with a stack trace; the body never leaks internals). The app shows that message to the
user, so write it for an operator.

## Verdicts

Every verdict comes from `backend/ceraflaw/verdict.py` ([ADR 0010](../architecture/adr/0010-verdict-rules.md)).
Bounds: FAIL when confidence `>= fail`, REVIEW when `review <= c < fail`.

- **Spot-check:** overlapping boxes (IoU > 0.5) are merged first. FAIL if any detection
  is `>= fail` or two or more are `>= review`; REVIEW for any crack (from the detection
  threshold up) or another defect `>= review`; otherwise PASS. Non-crack detections below
  `review` stay in `detections` as evidence but do not change the verdict.
- **Line run (interim, until per-tile verdicts):** PASS with nothing counted; FAIL once
  counted defects reach `run_fail_defects` (default 5) or a counted crack reached `fail`;
  otherwise REVIEW. `/api/detection/status` shows this as `live_verdict` while the run is
  open, with `alert: true` once it would FAIL.
- `crack_always_fails: true` makes any crack FAIL in both modes.
- A started run has `status: running` and `verdict: INCOMPLETE`. A run cut short by a
  camera or model error, or by a backend restart, is saved as `status: incomplete`.
- A REVIEW can be resolved once as PASS or FAIL. `ai_verdict` keeps the engine's answer;
  `final_verdict` and `verdict` show the human decision.

## Objects

**Status**

```json
{
  "running": true,
  "batch_id": "B-2026-118",
  "tile_size": "60x60",
  "counts": {"edge_chipping_count": 3, "surface_defect_count": 1, "line_crack_count": 0},
  "error": null,
  "inspection_id": 12,
  "active_model": "model_n.pt",
  "live_verdict": "REVIEW",
  "alert": false,
  "run_fail_defects": 5
}
```

**Thresholds**

```json
{
  "detection": 0.25,
  "review": 0.4,
  "fail": 0.6,
  "crack_always_fails": false,
  "run_fail_defects": 5,
  "rule_version": "2026.12-1",
  "customised": false
}
```

**Inspection** (one history row)

```json
{
  "id": 12,
  "batch_id": "B-2026-118",
  "tile_size": "60x60",
  "started_at": "2026-12-18T09:15:02+00:00",
  "ended_at": "2026-12-18T09:47:40+00:00",
  "edge_chipping_count": 3,
  "surface_defect_count": 1,
  "line_crack_count": 0,
  "source_type": "line",
  "status": "completed",
  "verdict": "PASS",
  "ai_verdict": "REVIEW",
  "final_verdict": "PASS",
  "rule_version": "2026.12-1",
  "detection_conf": 0.25,
  "review_conf": 0.4,
  "fail_conf": 0.6,
  "model_name": "model_n.pt",
  "model_sha256": "9f2c...",
  "resolved_by": "Ana",
  "resolved_at": "2026-12-18T10:02:11+00:00",
  "resolution_reason": "Glaze vein, not a crack"
}
```

## Try it

```bash
curl http://127.0.0.1:5000/api/health
curl -X POST http://127.0.0.1:5000/api/detection/start \
  -H 'Content-Type: application/json' -d '{"batch_id":"TEST-1","tile_size":"60x60"}'
curl http://127.0.0.1:5000/api/detection/status
curl -o frame.jpg http://127.0.0.1:5000/api/detection/frame
curl -X POST http://127.0.0.1:5000/api/detection/stop
curl http://127.0.0.1:5000/api/history
curl 'http://127.0.0.1:5000/api/history?verdict=REVIEW&limit=50'
curl -X PUT http://127.0.0.1:5000/api/settings/thresholds \
  -H 'Content-Type: application/json' -d '{"fail":0.65,"run_fail_defects":3}'
curl -X POST http://127.0.0.1:5000/api/inspections/12/resolve \
  -H 'Content-Type: application/json' \
  -d '{"verdict":"PASS","reason":"Glaze vein, not a crack","resolved_by":"Ana"}'
```

Open `http://127.0.0.1:5000/api/detection/stream` in a browser to watch the live feed.

## Changing the API

1. Add or change the route in `backend/ceraflaw/app.py` and a test in `backend/tests/test_app.py`.
2. Update the client in `frontend/lib/src/api/ceraflaw_api.dart`, its models and `test/api_test.dart`, plus `FakeBackend` in `test/helpers.dart`.
3. Update `openapi.yaml` and the table above.
4. Breaking changes need a major version bump. Prefer adding fields over changing them.

The `add-api-endpoint` Claude skill walks through these steps.
