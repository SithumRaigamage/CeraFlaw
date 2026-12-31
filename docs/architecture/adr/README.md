# Architecture decision records

An ADR records one significant decision: the context, what was decided, and the
consequences. Records are never edited after they are accepted; a later ADR
supersedes an earlier one instead.

| # | Decision | Status |
|---|---|---|
| [0001](0001-record-architecture-decisions.md) | Record architecture decisions | Accepted |
| [0002](0002-monorepo.md) | Backend and app in one repository | Accepted |
| [0003](0003-flask-rest-api.md) | Flask REST API served by Waitress | Accepted |
| [0004](0004-sqlite-storage.md) | SQLite for inspection history | Accepted |
| [0005](0005-flutter-desktop.md) | Flutter for the desktop app | Accepted |
| [0006](0006-yolo-line-counting.md) | YOLO detection with centroid tracking and a counting line | Accepted |
| [0007](0007-polling-live-view.md) | Polling for live status and frames | Accepted |
| [0008](0008-branching-model.md) | develop/main branching with PRs | Accepted |
| [0009](0009-mobile-first-hybrid.md) | Mobile-first hybrid architecture | Accepted |
| [0010](0010-verdict-rules.md) | One verdict engine for PASS / REVIEW / FAIL | Accepted |
| [0011](0011-per-tile-model-gate.md) | Per-tile recall on a frozen, tile-grouped test split gates model releases | Accepted |
| [0012](0012-rf-detr-and-extended-taxonomy.md) | RF-DETR detector, eight-class taxonomy and counts stored as data | Proposed |
| [0013](0013-backups.md) | Nightly zip backups with offline restore | Accepted |
| [0015](0015-bundled-backend.md) | Bundle the backend inside the desktop app | Accepted |

New records: copy [template.md](template.md), take the next number, and add a row above.
