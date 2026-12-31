# API reference

The backend serves JSON over HTTP at `http://127.0.0.1:5000` by default. The
machine-readable contract is [`openapi.yaml`](openapi.yaml) (OpenAPI 3.1); paste it
into [editor.swagger.io](https://editor.swagger.io) or any OpenAPI viewer to browse it.

When `CERAFLAW_API_KEY` is set, every route except `/api/health` (the legacy `/` and
`/get_counts` included) needs a matching `X-API-Key` header (401 without it). Ten
different wrong keys from one client address within 60 s answer `429` with a
`Retry-After` header until the window passes; a missing key or the same stale key
repeated is not counted. Otherwise there is no authentication; keep the default
`CERAFLAW_HOST=127.0.0.1` unless the network is trusted.

A request whose `Host` header is a name other than `localhost`, an IP address or a name
in `CERAFLAW_ALLOWED_HOSTS` gets `403 {"error": "Host not allowed"}` (DNS-rebinding
guard). Browser CORS is limited to pages served from this machine unless
`CERAFLAW_CORS_ORIGINS` says otherwise (see [configuration](../operations/configuration.md)).

## Endpoints

| Method | Path | Success | Errors |
|---|---|---|---|
| GET | `/api/health` | 200 `{"status": "ok", "version": "1.0.0", "active_model": "model_n.pt", "station": "...", "server_time": "...", "license": "AGPL-3.0-only", "source_url": "..."}` | |
| POST | `/api/inspect/image` | 200 SpotCheckResult (verdict or RETAKE, counts, detections, thresholds, rule version, annotated JPEG); requires `operator`; accepts JPEG, PNG, HEIC with EXIF rotation | 400 invalid image or missing operator, 413 over `CERAFLAW_MAX_UPLOAD_MB`, 500 inference error |
| POST | `/api/detection/start` | 201 Status (requires `operator`; optional `"source": "demo"`, `confirm_tile_size`) | 400 missing or invalid field, 409 already running or `tile_size_mismatch`, 500 camera or model failed to start |
| POST | `/api/detection/stop` | 200 Status with final counts and `verdict` (`INCOMPLETE` if the worker failed or zero frames ran) | 409 not running |
| GET | `/api/detection/status` | 200 Status with `live_verdict` and `alert` | |
| GET | `/api/detection/frame` | 200 JPEG | 404 no frame yet |
| GET | `/api/detection/stream` | 200 MJPEG stream | 503 when 4 live views are already open (poll `/api/detection/frame` instead) |
| GET | `/api/analytics/summary` | 200 KPI summary: PASS, open REVIEW, FAIL, INCOMPLETE, running; pass rate = PASS / (PASS + FAIL); `include_demo=true` shows demo rows | |
| GET | `/api/models` | 200 list of available `.pt` weights | |
| POST | `/api/models/select` | 200 `{"active_model": "..."}` | 400 missing model, 404 not found, 409 running |
| GET | `/api/settings/thresholds` | 200 Thresholds | |
| PUT | `/api/settings/thresholds` | 200 Thresholds (partial update, saved across restarts) | 400 invalid value, 409 run in progress |
| DELETE | `/api/settings/thresholds` | 200 Thresholds reset to `CERAFLAW_*` values | 409 run in progress |
| GET | `/api/settings/alerts` | 200 AlertRules | |
| PUT | `/api/settings/alerts` | 200 AlertRules (partial update, saved across restarts) | 400 invalid value |
| DELETE | `/api/settings/alerts` | 200 AlertRules reset to `CERAFLAW_*` values | |
| GET | `/api/alerts` | 200 `{"alerts": [...], "unacknowledged_count": N}`; query `acknowledged`, `resolved`, `batch_id`, `rule`, `severity`, `limit`, `offset` | 400 invalid filter |
| POST | `/api/alerts/{id}/acknowledge` | 200 acknowledged Alert (needs `acknowledged_by`, optional `comment`) | 400, 404, 409 already acknowledged |
| GET | `/api/history` | 200 list of Inspection; query `verdict`, `status`, `batch_id` (normalised), `shift`, `shift_date`, `date_from`, `date_to`, `include_demo`, `include_deleted`, `limit` (1-1000, default 500), `offset` | 400 invalid filter |
| GET | `/api/inspections/{id}` | 200 Inspection | 404 |
| DELETE | `/api/inspections/{id}` | 200 Inspection soft deleted (needs `reason`, `deleted_by`), restorable for 30 days | 400, 404, 409 already deleted |
| POST | `/api/inspections/{id}/restore` | 200 restored Inspection | 404, 409 not deleted or older than 30 days |
| POST | `/api/inspections/{id}/resolve` | 200 Inspection with `final_verdict` set | 400 missing or invalid field, 404, 409 not an open REVIEW |
| POST | `/api/inspections/{id}/reopen` | 200 Inspection back to REVIEW (needs `reason`, `reopened_by`) | 400, 404, 409 not resolved |
| POST | `/api/inspections/{id}/batch` | 200 Inspection with corrected normalised batch ID | 400 invalid ID, 404 |
| POST | `/api/inspections/{id}/demo` | 200 Inspection with `is_demo` set | 400, 404 |
| POST | `/api/inspections/{id}/takeover` | 200 running Inspection with new `operator` | 400, 404, 409 not running |
| GET | `/api/inspections/{id}/image` | 200 annotated JPEG evidence for a spot-check | 404 |
| GET | `/api/batches/{batch_id}` | 200 BatchView: records, verdict counts, disposition, groups, corrections; `include_demo=true` | 400 invalid ID |
| POST | `/api/batches/merge` | 200 `{"source", "target", "merged"}` with a correction log | 400 |
| GET | `/api/handoff?at=` | 200 Handoff summary for the previous shift | 400 bad time |
| GET | `/api/handoffs?limit=` | 200 Handoffs saved at each shift end, newest first (S7) | 400 bad limit |
| GET | `/api/handoffs/{shift_date}/{shift}` | 200 One saved handoff | 400 bad date, 404 not saved |
| GET | `/api/notes` | 200 list of Note; query `batch_id`, `inspection_id`, `carry_over` | 400 |
| POST | `/api/notes` | 201 Note (needs `title`, `message`, `author`) | 400 |
| DELETE | `/api/notes/{note_id}` | 204 | 404 |
| GET | `/api/history/export` | 200 `text/csv` attachment; query `batch_id`, `verdict`, `include_demo`, `include_deleted` | |
| DELETE | `/api/history` | 200 `{"exported", "deleted"}` after a CSV export; only with `CERAFLAW_ALLOW_PURGE=true` | 403 disabled |
| GET | `/api/backups` | 200 BackupStatus: schedule, retention, `next_run`, `running`, `last_error` and `backups` newest first | |
| POST | `/api/backups` | 201 Backup entry, made now (database copy, evidence images, manifest) | 409 a backup is already running, 500 backup failed (disk, share) |
| GET | `/api/backups/{name}` | 200 `application/zip` attachment, for copying off the station | 404 unknown name |
| POST | `/api/backups/{name}/verify` | 200 `{"name", "ok", "problems", "inspections", "images", "created_at"}` | 404 unknown name |
| POST | `/` (form `start=1`) | 200 Status | Deprecated |
| GET | `/?stop=1` | 200 Status | Deprecated |
| GET | `/get_counts` | 200 Counts | Deprecated |

Errors always have the shape `{"error": "<message>"}`, also for unknown routes (404),
wrong methods (405), oversized uploads (413) and unexpected server errors (500, logged
with a stack trace; the body never leaks internals). The app shows that message to the
user, so write it for an operator.

## Verdicts

Every verdict comes from `backend/ceraflaw/verdict.py` ([ADR 0010](../architecture/adr/0010-verdict-rules.md)).
Bounds: FAIL when confidence `>= fail`, REVIEW when `review <= c < fail`. Current
rule version: `2026.12-2`.

- **Photo gate:** before inference, `/api/inspect/image` checks size (>= 320 px),
  exposure, blur and one-tile framing. A failed photo gets `verdict: RETAKE` with a
  plain `reason`, `saved: false` and `inspection_id: null`; nothing is saved. A
  supervisor can pass `override_by` and `override_reason` to continue; the override is
  stored on the record.
- **Spot-check:** boxes for the same defect merge at IoU >= 0.3 or by containment; boxes
  of different classes merge at IoU > 0.5. FAIL if any detection
  is `>= fail` or two or more are `>= review`; REVIEW for any crack (from the detection
  threshold up) or another defect `>= review`; otherwise PASS. Non-crack detections below
  `review` stay in `detections` as evidence but do not change the verdict.
- **Line run (interim, until per-tile verdicts):** PASS with nothing counted; FAIL once
  counted defects reach `run_fail_defects` (default 5) or a counted crack reached `fail`;
  otherwise REVIEW. `/api/detection/status` shows this as `live_verdict` while the run is
  open, with `alert: true` once it would FAIL.
- `crack_always_fails: true` makes any crack FAIL in both modes.
- A started run has `status: running` and `verdict: INCOMPLETE`. A run cut short by a
  camera or model error, a zero-frame run, or a backend restart is saved as
  `status: incomplete` with no verdict. The run keeps the thresholds and model from its
  start.
- A REVIEW can be resolved once as PASS or FAIL. `ai_verdict` keeps the engine's answer;
  `final_verdict` and `verdict` show the human decision. A resolved REVIEW can be reopened
  with a reason; the change is logged.
- Batch IDs are normalised (trim, upper-case, collapse spaces, drop invisible characters)
  and validated; an optional `CERAFLAW_BATCH_PATTERN` regex applies. Old rows are matched
  by normalised ID, and a supervisor can merge duplicate spellings with a logged
  correction.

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
  "run_fail_defects": 5,
  "operator": "Nimal",
  "station": "line-1-pc",
  "shift": "A"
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
  "rule_version": "2026.12-2",
  "customised": false
}
```

**AlertRules**

```json
{
  "enabled": true,
  "batch_fail_rate_pct": 20.0,
  "batch_min_records": 5,
  "line_defect_limit": 5,
  "crack_alert": true,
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
  "rule_version": "2026.12-2",
  "detection_conf": 0.25,
  "review_conf": 0.4,
  "fail_conf": 0.6,
  "model_name": "model_n.pt",
  "model_sha256": "9f2c...",
  "resolved_by": "Ana",
  "resolved_at": "2026-12-18T10:02:11+00:00",
  "resolution_reason": "Glaze vein, not a crack",
  "operator": "Nimal",
  "station": "line-1-pc",
  "shift": "A",
  "shift_date": "2026-12-18",
  "is_demo": 0,
  "deleted_at": null
}
```

**BackupStatus** (`GET /api/backups`)

```json
{
  "enabled": true,
  "schedule_time": "02:00",
  "timezone": "Asia/Colombo",
  "retention_days": 30,
  "next_run": "2026-12-20T20:30:00+00:00",
  "running": false,
  "last_error": null,
  "backups": [
    {
      "name": "ceraflaw-backup-20261219T203000Z.zip",
      "size_bytes": 1835008,
      "created_at": "2026-12-19T20:30:00+00:00",
      "inspections": 412,
      "images": 96,
      "app_version": "1.0.0",
      "readable": true
    }
  ]
}
```

A backup is a zip with `ceraflaw.db` (a consistent online copy), `images/<id>.jpg` and
`manifest.json` with SHA-256 checksums. Backups run nightly at `CERAFLAW_BACKUP_TIME` in
`CERAFLAW_TIMEZONE`, and again right after start-up if the station was off at that time.
Ones older than `CERAFLAW_BACKUP_RETENTION_DAYS` are deleted, but the newest is always
kept. There is no restore endpoint: restoring replaces the live database, so it is done
with the backend stopped (`python -m ceraflaw.backup restore FILE --yes`, see
[deployment](../operations/deployment.md#backup-and-restore)). Backups hold every
record, so protect the download with `CERAFLAW_API_KEY` on any shared network.

**RETAKE result** (spot-check, nothing saved)

```json
{
  "verdict": "RETAKE",
  "ai_verdict": null,
  "reason": "Photo is blurred (hold steady and retake)",
  "quality": {"ok": false, "reason": "Photo is blurred (hold steady and retake)", "blur_score": 5.0, "mean_brightness": 120.0, "tiles": 1},
  "batch_id": "SPOT-01",
  "tile_size": "60x60",
  "inspection_id": null,
  "saved": false
}
```

## Try it

```bash
curl http://127.0.0.1:5000/api/health
curl -X POST http://127.0.0.1:5000/api/detection/start \
  -H 'Content-Type: application/json' \
  -d '{"batch_id":"TEST-1","tile_size":"60x60","operator":"Nimal"}'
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
curl http://127.0.0.1:5000/api/batches/TEST-1
curl 'http://127.0.0.1:5000/api/handoff?at=2026-12-19T15:00:00Z'
curl http://127.0.0.1:5000/api/handoffs/2026-12-19/A
curl -X POST http://127.0.0.1:5000/api/backups
curl -OJ http://127.0.0.1:5000/api/backups/ceraflaw-backup-20261220T020000Z.zip
```

When `CERAFLAW_API_KEY` is set, add `-H 'X-API-Key: <key>'` to every `/api/*` request.

Open `http://127.0.0.1:5000/api/detection/stream` in a browser to watch the live feed.

## Changing the API

1. Add or change the route in `backend/ceraflaw/app.py` and a test in `backend/tests/test_app.py`.
2. Update the client in `frontend/lib/src/api/ceraflaw_api.dart`, its models and `test/api_test.dart`, plus `FakeBackend` in `test/helpers.dart`.
3. Update `openapi.yaml` and the table above.
4. Breaking changes need a major version bump. Prefer adding fields over changing them.

The `add-api-endpoint` Claude skill walks through these steps.
