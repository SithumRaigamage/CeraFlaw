---
name: change-db-schema
description: Change the CeraFlaw SQLite schema safely - new table or column, guarded migration for existing databases, tests and docs/data/database.md. Use whenever a task edits SCHEMA or queries in backend/ceraflaw/db.py or needs to store new data.
---

# Change the database schema

Factories keep their `ceraflaw.db` across upgrades, so every schema change must upgrade
an existing database in place without losing rows.

1. **Design first.** Name new columns `snake_case`; count columns end in `_count` and are
   `INTEGER NOT NULL DEFAULT 0`. Timestamps are UTC ISO 8601 text (see `_now()`). New
   `NOT NULL` columns need a default so old rows stay valid.
2. **Edit `backend/ceraflaw/db.py`.**
   - Update `SCHEMA` (used for new databases) and `COLUMNS` if it lists the column.
   - Add an idempotent migration that runs in `__init__` after `SCHEMA`: check
     `PRAGMA table_info(<table>)` and only then `ALTER TABLE ... ADD COLUMN ...`. For
     anything `ALTER TABLE` can't do, copy into a new table inside one transaction.
   - If migrations start to pile up, track a version with `PRAGMA user_version`.
   - Keep every query under the existing `threading.Lock`; the worker thread and the
     Waitress threads share one connection.
   - Use `?` placeholders only. Never build SQL from request values.
3. **Tests in `backend/tests/test_db.py`:**
   - a fresh database has the new shape;
   - an old-schema database (create it with the previous `CREATE TABLE` text) upgrades,
     keeps its rows, and running the migration twice is harmless;
   - API tests in `test_app.py` if the data is exposed.
4. **Docs in the same change:** `docs/data/database.md` (schema block, column table,
   lifecycle), `docs/api/openapi.yaml` and `docs/api/README.md` if payloads change,
   `docs/architecture/security-architecture.md` if the column holds personal or
   sensitive data, and `CHANGELOG.md`.
5. Run `ruff check . && python -m pytest` from `backend/`, then `/update-docs`.
