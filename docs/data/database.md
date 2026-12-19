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
    string verdict "PASS | REVIEW | FAIL"
  }
```

## Schema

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
    verdict              TEXT    NOT NULL DEFAULT 'PASS'
);
```

| Column | Meaning |
|---|---|
| `id` | Row ID, increasing. History is listed newest first by this. |
| `batch_id` | Batch ID typed by the operator, trimmed. |
| `tile_size` | Tile size text, for example `60x60`. |
| `started_at` | UTC time the inspection started, ISO 8601 with seconds, for example `2026-12-18T09:15:02+00:00`. |
| `ended_at` | UTC time it was finished. `NULL` while running, or if the backend stopped before Finish was pressed. |
| `*_count` | Defects counted per type. Written once, when the inspection finishes. |

## Lifecycle

1. `POST /api/detection/start` inserts a row with `started_at` and zero counts.
2. Counts live in memory while detection runs.
3. `POST /api/detection/stop` sets `ended_at` and the final counts.
4. `DELETE /api/history` deletes every row.

If the backend process is killed mid-run, the row stays with `ended_at = NULL` and
zero counts.

## Concurrency

One connection is shared by the Flask threads (`check_same_thread=False`) and guarded
by a `threading.Lock`. Only one backend process should use a database file.

## Backup and restore

Stop the backend, copy the `.db` file, start it again. To restore, stop the backend
and replace the file. For a live backup use `sqlite3 ceraflaw.db ".backup backup.db"`.

## Inspecting data

```bash
sqlite3 backend/data/ceraflaw.db \
  "SELECT id, batch_id, started_at, edge_chipping_count + surface_defect_count + line_crack_count AS total FROM inspections ORDER BY id DESC LIMIT 10;"
```

## Changing the schema

There is no migration tool yet, and `CREATE TABLE IF NOT EXISTS` will not alter an
existing table. When the schema first changes:

1. Add a `schema_version` table (or use `PRAGMA user_version`).
2. Apply numbered migrations in `Database.__init__` for versions below the current one.
3. Add a test that opens a database created with the previous schema.
4. Record the change in this document and in `CHANGELOG.md`.
