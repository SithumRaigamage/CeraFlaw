# 0013. Nightly zip backups with offline restore

- Status: Accepted
- Date: 2026-12-20

## Context

All QC history (verdicts, provenance, resolutions, evidence images) lives in one SQLite
file and an image folder on the station PC (ADR 0004). A disk failure or a mistaken
delete loses it, and a plant will not buy a QC system that cannot recover its records
(CF-2308, audit finding G6). Stations run unattended, are switched off at night in some
plants, and may be writing a line run at any time.

## Decision

- The backend makes one zip per backup: `ceraflaw.db`, `images/<id>.jpg` and
  `manifest.json` with the app version, time, inspection count and a SHA-256 per file.
- The database is copied with SQLite's online backup API under the connection lock, so
  backups need no downtime and never capture a half-written transaction.
- A scheduler thread backs up nightly at `CERAFLAW_BACKUP_TIME` in the station time
  zone. It is due whenever no backup exists since the last slot, so a station that was
  off catches up when it starts. Retention deletes backups older than
  `CERAFLAW_BACKUP_RETENTION_DAYS`, but always keeps the newest.
- The API can list, create, download and verify backups. **Restore has no endpoint**:
  it replaces the database under a running server and could be triggered remotely. It
  runs from the CLI with the backend stopped. It verifies the backup first and renames
  the current files instead of deleting them.
- Backups are written to a temporary file in the target folder and renamed into
  place, so a crash never leaves a half-written backup that looks complete.

## Consequences

- Recovery is a documented, testable procedure; the release checklist can include a
  restore test.
- Backups on the default folder share the database's disk. Surviving a disk failure
  needs `CERAFLAW_BACKUP_DIR` on another disk or share, or regular downloads. The docs
  say so, and this cannot be enforced in software.
- Backups are not encrypted and contain every record; access control is the folder's
  permissions and the API key.
- Images are copied in full every night. That is fine for thousands of spot-checks, but
  incremental or cloud backups (CF-1305, CF-1306) will be needed at fleet scale.
