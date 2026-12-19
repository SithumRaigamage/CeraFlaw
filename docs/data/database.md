# Database

Inspection history is one SQLite file, by default `backend/data/ceraflaw.db`
(`/data/ceraflaw.db` in Docker). Set `CERAFLAW_DB_PATH` to move it. The folder is
created on start, and the schema is created if it does not exist
(`backend/ceraflaw/db.py`).

## Entity-Relationship Diagram

```mermaid
erDiagram
  INSPECTIONS {
    int id PK
    string batch_id
    string tile_size
    string started_at
    string ended_at
    int edge_chipping_count
    int surface_defect_count
    int line_crack_count
    string source_type "line | spot_check"
    string verdict "PASS | REVIEW | FAIL | INCOMPLETE"
    string status "running | completed | incomplete"
    string ai_verdict "PASS | REVIEW | FAIL"
    string final_verdict "PASS | REVIEW | FAIL"
    string rule_version
    float detection_conf
    float review_conf
    float fail_conf
    string model_name
    string model_sha256
    string resolved_by
    string resolved_at
    string resolution_reason
  }
  SETTINGS {
    string key PK
    string value "JSON"
    string updated_at
  }
```

## Schema

New databases are created with this, then the columns below are added by migration
(`ADDED_COLUMNS` in `db.py`), so new and upgraded databases end up identical.

```sql
CREATE TABLE IF NOT EXISTS inspections (
    id                   INTEGER PRIMARY KEY AUTOINCREMENT,
    batch_id             TEXT    NOT NULL,
    tile_size            TEXT    NOT NULL,
    started_at           TEXT    NOT NULL,
    ended_at             TEXT,
    edge_chipping_count  INTEGER NOT NULL DEFAULT 0,
    surface_defect_count INTEGER NOT NULL DEFAULT 0,
    line_crack_count     INTEGER NOT NULL DEFAULT 0,
    source_type          TEXT    NOT NULL DEFAULT 'line',
    verdict              TEXT    NOT NULL DEFAULT 'INCOMPLETE'
);
CREATE TABLE IF NOT EXISTS settings (
    key        TEXT PRIMARY KEY,
    value      TEXT NOT NULL,
    updated_at TEXT NOT NULL
);
-- added by migration
ALTER TABLE inspections ADD COLUMN status TEXT NOT NULL DEFAULT 'completed';
ALTER TABLE inspections ADD COLUMN ai_verdict TEXT;
ALTER TABLE inspections ADD COLUMN final_verdict TEXT;
ALTER TABLE inspections ADD COLUMN rule_version TEXT;
ALTER TABLE inspections ADD COLUMN detection_conf REAL;
ALTER TABLE inspections ADD COLUMN review_conf REAL;
ALTER TABLE inspections ADD COLUMN fail_conf REAL;
ALTER TABLE inspections ADD COLUMN model_name TEXT;
ALTER TABLE inspections ADD COLUMN model_sha256 TEXT;
ALTER TABLE inspections ADD COLUMN resolved_by TEXT;
ALTER TABLE inspections ADD COLUMN resolved_at TEXT;
ALTER TABLE inspections ADD COLUMN resolution_reason TEXT;
CREATE INDEX IF NOT EXISTS idx_inspections_batch ON inspections(batch_id);
CREATE INDEX IF NOT EXISTS idx_inspections_verdict ON inspections(verdict);
```

| Column | Meaning |
|---|---|
| `id` | Row ID, increasing. History is listed newest first by this. |
| `batch_id` | Batch ID typed by the operator, trimmed. |
| `tile_size` | Tile size text, for example `60x60`. |
| `started_at` | UTC time the inspection started, ISO 8601 with seconds, for example `2026-12-18T09:15:02+00:00`. |
| `ended_at` | UTC time it was finished. `NULL` while running, or if the backend stopped before Finish was pressed. |
| `*_count` | Defects counted per type. Saved every 5 seconds while a run is open and again when it finishes. |
| `source_type` | `line` (conveyor run) or `spot_check` (one photo). |
| `verdict` | What history and KPIs show: the final verdict of a completed record, `INCOMPLETE` while running or when the run never finished. |
| `status` | `running`, `completed` or `incomplete`. |
| `ai_verdict` | Verdict from `verdict.py`. Never changed by a person. `NULL` when not completed. |
| `final_verdict` | Equals `ai_verdict` until a REVIEW is resolved to PASS or FAIL. |
| `rule_version` | `verdict.RULE_VERSION` that produced `ai_verdict`. `NULL` for records made before the verdict engine. |
| `detection_conf`, `review_conf`, `fail_conf` | Thresholds in force for this record. |
| `model_name`, `model_sha256` | Weights file and its SHA-256 (`NULL` if the file could not be read). |
| `resolved_by`, `resolved_at`, `resolution_reason` | Who resolved a REVIEW, when (UTC) and why. |

`settings` holds API-changed values as JSON. Today the only key is `thresholds`, the
fields changed through `PUT /api/settings/thresholds`; they override the `CERAFLAW_*`
defaults until `DELETE /api/settings/thresholds`.

## Lifecycle

1. `POST /api/detection/start` inserts a row with `status = running`,
   `verdict = INCOMPLETE`, zero counts and the thresholds and model in force.
2. While detection runs, counts are written to the row every 5 seconds.
3. `POST /api/detection/stop` sets `ended_at`, the final counts and the line-run verdict
   (`status = completed`). If the worker stopped on an error, the run is saved as
   `status = incomplete` with no verdict.
4. A spot-check with `save` on inserts one completed row.
5. `POST /api/inspections/{id}/resolve` sets `final_verdict`, `verdict` and the
   `resolved_*` columns of an open REVIEW, once.
6. `DELETE /api/history` deletes every row.

If the backend process is killed mid-run, the row keeps its last saved counts. On the
next start, `Database` marks every `running` row `incomplete`, so it never counts as PASS.

## Migrations

`Database._migrate` reads `PRAGMA table_info(inspections)` and adds each missing column
from `ADDED_COLUMNS`. When `status` is first added, existing rows with
`ended_at IS NULL` become `incomplete` / `INCOMPLETE` (they used to be stored as PASS),
and completed rows get `ai_verdict = final_verdict = verdict`. Older line-run verdicts
keep the old any-defect rule and have `rule_version = NULL`. Running the migration
again does nothing (`tests/test_db.py::test_upgrade_from_v1_marks_unfinished_runs_incomplete`).

## Concurrency

One connection is shared by the Flask threads (`check_same_thread=False`) and guarded
by a `threading.Lock`. File databases use WAL journaling with `synchronous=NORMAL` and a
10 second busy timeout. Only one backend process should use a database file.

## Backup and restore

Stop the backend, copy the `.db` file, start it again. To restore, stop the backend
and replace the file. For a live backup use `sqlite3 ceraflaw.db ".backup backup.db"`.

## Inspecting data

```bash
sqlite3 backend/data/ceraflaw.db \
  "SELECT id, batch_id, started_at, edge_chipping_count + surface_defect_count + line_crack_count AS total FROM inspections ORDER BY id DESC LIMIT 10;"
```

## Changing the schema

1. Add the column to `ADDED_COLUMNS` in `db.py` (and to `COLUMNS` if the API returns it).
   Never edit or reorder existing entries.
2. Backfill existing rows inside `_migrate`, guarded by the column being new.
3. Add a test that opens a database created with the previous schema.
4. Record the change in this document and in `CHANGELOG.md`.

The `change-db-schema` Claude skill walks through these steps.
