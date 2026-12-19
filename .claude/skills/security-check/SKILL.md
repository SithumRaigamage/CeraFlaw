---
name: security-check
description: Security review of a CeraFlaw change against the project's threat model - API input, auth, file and camera access, secrets, dependencies - and keep docs/architecture/security-architecture.md in sync. Use before a PR that touches API routes, auth, sync, uploads, config, Docker or dependencies.
---

# Security check

CeraFlaw runs on factory networks, takes uploads and camera frames, and is moving to
cloud sync and sign-in. Review the diff (`git diff origin/develop...HEAD`) for:

1. **Input handling** (`backend/ceraflaw/app.py`): every JSON field validated for type,
   length and allowed values; errors go through `error(message, status)` without stack
   traces or file paths; uploaded images checked for type and size before decoding;
   no user value reaches a file path, shell command or SQL string.
2. **Auth and access**: new routes follow the current auth model (check
   `docs/architecture/security-architecture.md`); destructive routes such as
   `DELETE /api/history` are not open to anonymous callers once auth exists; tokens
   are never logged or put in URLs.
3. **Network exposure**: the backend binds to `127.0.0.1` by default; anything that
   widens that (CORS, `0.0.0.0`, Docker ports) is deliberate and documented.
4. **Secrets**: nothing in code, tests, fixtures, logs or `.env.example` values. Config
   reads `CERAFLAW_*` env vars through `Config`.
5. **App side**: backend URL and tokens stored with secure storage on mobile, HTTPS for
   any non-localhost backend, no sensitive data in debug prints.
6. **Dependencies**: new packages are maintained and pinned with a lower bound; run
   `pip-audit -r backend/requirements.txt` and `flutter pub outdated` when versions change.
7. **Model files**: weights load only from `backend/models/` or a configured path, never
   from a request.

Then:

- Update `docs/architecture/security-architecture.md` (create it if missing: assets,
  trust boundaries, threats, mitigations, open risks) and `SECURITY.md` if reporting
  steps change.
- Add a test for each fixed issue.
- Report findings by severity with file and line; say "no issues found" only for the
  areas you actually checked. For a deeper pass, use the built-in `/security-review`.
