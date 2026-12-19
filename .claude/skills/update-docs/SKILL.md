---
name: update-docs
description: Check which CeraFlaw docs a code change affects and update them so docs match the code. Use after finishing a feature or fix, before opening a PR, or when asked to sync or audit the docs.
---

# Keep docs in sync

1. Get the change set: `git diff --name-only origin/develop...HEAD` (plus uncommitted changes).
2. Map each changed area to the docs it affects:

   | Changed | Update |
   |---|---|
   | `backend/ceraflaw/app.py` routes or payloads | `docs/api/openapi.yaml`, `docs/api/README.md`, README API table |
   | `backend/ceraflaw/config.py` | `backend/.env.example`, `docs/operations/configuration.md`, README config table |
   | `backend/ceraflaw/db.py` schema | `docs/data/database.md` |
   | `detector.py`, `tracker.py`, models | `docs/ml/model-card.md`, `docs/architecture/overview.md`, ADR 0006 if the approach changed |
   | Auth, input validation, CORS/host, secrets, uploads | `docs/architecture/security-architecture.md`, `SECURITY.md` |
   | New dependency or version bump | `docs/architecture/tech-stack.md` |
   | New or changed screen, user-visible behaviour | `frontend/assets/manual.md`, `docs/product/user-stories.md` status |
   | Workflows in `.github/workflows/` | `docs/architecture/tech-stack.md` tooling table, `docs/operations/release-process.md` |
   | Commands, layout, conventions | `CLAUDE.md`, `backend/CLAUDE.md`, `frontend/CLAUDE.md`, `CONTRIBUTING.md` |
   | Anything a user would notice | `CHANGELOG.md` `[Unreleased]` |

3. Read each affected doc and the code, and fix every statement that is now wrong. Don't invent numbers; mark unknowns "to be filled".
4. Validate:
   - `npx markdownlint-cli2 "**/*.md"`
   - `python -m openapi_spec_validator docs/api/openapi.yaml` if the spec changed
   - relative links resolve (CI runs lychee offline).
5. Report which docs changed and anything you could not verify.
