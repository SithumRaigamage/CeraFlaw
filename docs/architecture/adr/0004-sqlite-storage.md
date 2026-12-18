# 0004. SQLite for inspection history

- Status: Accepted
- Date: 2026-12-18

## Context

The prototype wrote history to JSON files in the working directory and had unused
XAMPP/MySQL code. One station writes a few rows per shift.

## Decision

Store inspections in a single SQLite file at `CERAFLAW_DB_PATH`, using the standard
library `sqlite3` with one shared connection guarded by a lock. The schema is created
with `CREATE TABLE IF NOT EXISTS` on start.

## Consequences

No database server to install; backups are a file copy. Concurrent writers from many
stations are not supported. Schema changes need a migration step once real data exists
(see [database](../../data/database.md#changing-the-schema)).
