---
name: add-api-endpoint
description: Add or change a CeraFlaw backend REST endpoint end to end - Flask route, backend test, Dart client, app models and fakes, OpenAPI spec and docs. Use whenever a task touches backend/ceraflaw/app.py routes or the API contract.
---

# Add or change an API endpoint

Work through every step; the API contract lives in four places that must agree.

1. **Design**: path under `/api/`, method, request body, response shape, status codes. Errors are `{"error": "<operator-readable message>"}`. Prefer adding fields over renaming or removing them (removing is a breaking change and needs a major version).
2. **Backend route** in `backend/ceraflaw/app.py` inside `create_app`. Use `error(message, status)`. Put data access in `db.py` and detection logic in `worker.py`/`detector.py`, not in the route.
3. **Backend tests** in `backend/tests/test_app.py` using the `client` fixture: success, each error status, and edge cases. Add `test_db.py` tests for new queries. Run `ruff check . && python -m pytest` from `backend/`.
4. **Dart client** in `frontend/lib/src/api/ceraflaw_api.dart`: a typed method using `_send` and `_uri`; add or extend models in `lib/src/models/` with `fromJson`.
5. **App fakes and tests**: extend `FakeBackend` in `frontend/test/helpers.dart` to serve the route, add a test in `test/api_test.dart`, and a widget test if a screen uses it. Run `dart format lib test && flutter analyze && flutter test`.
6. **Docs**:
   - `docs/api/openapi.yaml`: path, schemas, responses. Validate with `python -m openapi_spec_validator docs/api/openapi.yaml` (`pip install openapi-spec-validator` if needed).
   - `docs/api/README.md` endpoint table, and the README API table.
   - `docs/architecture/overview.md` if the flow changed.
   - Story status in `docs/product/user-stories.md` if this delivers a story.
   - `CHANGELOG.md` under `[Unreleased]` → `Added`/`Changed`.
7. Summarise the contract change in the PR description.
