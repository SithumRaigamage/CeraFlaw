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
| POST | `/api/inspect/image` | 200 SpotCheckResult (verdict, counts, detections, annotated JPEG) | 400 invalid image, 500 inference error |
| POST | `/api/detection/start` | 201 Status (optional `"source": "demo"`) | 400 missing fields, 409 already running, 500 camera or model failed to start |
| POST | `/api/detection/stop` | 200 Status with final counts | 409 not running |
| GET | `/api/detection/status` | 200 Status | |
| GET | `/api/detection/frame` | 200 JPEG | 404 no frame yet |
| GET | `/api/detection/stream` | 200 MJPEG stream | |
| GET | `/api/analytics/summary` | 200 KPI summary, pass rate, defect distribution | |
| GET | `/api/models` | 200 list of available `.pt` weights | |
| POST | `/api/models/select` | 200 `{"active_model": "..."}` | 400 missing model, 404 not found, 409 running |
| GET | `/api/history` | 200 list of Inspection | |
| GET | `/api/history/export` | 200 `text/csv` attachment | |
| DELETE | `/api/history` | 204 | |
| POST | `/` (form `start=1`) | 200 Status | Deprecated |
| GET | `/?stop=1` | 200 Status | Deprecated |
| GET | `/get_counts` | 200 Counts | Deprecated |

Errors always have the shape `{"error": "<message>"}`. The app shows that message to
the user, so write it for an operator.

## Objects

**Status**

```json
{
  "running": true,
  "batch_id": "B-2026-118",
  "tile_size": "60x60",
  "counts": {"edge_chipping_count": 3, "surface_defect_count": 1, "line_crack_count": 0},
  "error": null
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
  "line_crack_count": 0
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
```

Open `http://127.0.0.1:5000/api/detection/stream` in a browser to watch the live feed.

## Changing the API

1. Add or change the route in `backend/ceraflaw/app.py` and a test in `backend/tests/test_app.py`.
2. Update the client in `frontend/lib/src/api/ceraflaw_api.dart`, its models and `test/api_test.dart`, plus `FakeBackend` in `test/helpers.dart`.
3. Update `openapi.yaml` and the table above.
4. Breaking changes need a major version bump. Prefer adding fields over changing them.

The `add-api-endpoint` Claude skill walks through these steps.
