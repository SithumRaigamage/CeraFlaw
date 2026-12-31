# Contributing to CeraFlaw

Thanks for helping. This guide covers setup, the workflow and the standards a change
must meet. Please also read the [code of conduct](CODE_OF_CONDUCT.md).

## Set up

You need Git, Python 3.11+ and the Flutter stable SDK.

```bash
git clone https://github.com/SithumRaigamage/CeraFlaw.git
cd CeraFlaw
git checkout develop

# backend
cd backend
python -m venv .venv && source .venv/bin/activate     # Windows: .venv\Scripts\activate
pip install -r requirements.txt -r requirements-dev.txt
CERAFLAW_CAMERA=tests/data/sample.mp4 python -m ceraflaw

# app (second terminal)
cd frontend
flutter pub get
flutter run -d macos        # or windows / linux
```

New to the code? Read [docs/architecture/overview.md](docs/architecture/overview.md)
first. All documentation is indexed in [docs/README.md](docs/README.md).

## Workflow

- `main` is released code. `develop` is the integration branch. Never push to either directly.
- Branch off `develop` and name branches by type: `feature/<name>`, `fix/<name>`,
  `chore/<name>`, `docs/<name>`.
- Keep a pull request to one purpose. Open it into `develop` and fill in the template.
- CI must pass and the PR must be reviewed before merging. Prefer **squash and merge**.
- Releases are described in [docs/operations/release-process.md](docs/operations/release-process.md).

## Commit messages

Use [Conventional Commits](https://www.conventionalcommits.org/):

```text
<type>(<optional scope>): <imperative summary>

<optional body explaining why>
```

Types: `feat`, `fix`, `docs`, `test`, `refactor`, `perf`, `chore`, `ci`, `build`.
Scopes: `backend`, `app`, `docs`, `ci`. Example: `fix(backend): save run when the video ends`.
Mark breaking changes with `!` after the type and a `BREAKING CHANGE:` footer.

## Standards

### Backend (Python)

- Ruff clean: `ruff check backend` (rules in `backend/ruff.toml`, line length 100).
- Type hints on public functions; `from __future__ import annotations` at the top of modules.
- No camera, network or model in tests: inject fakes (see `tests/conftest.py`).
- Configuration only through `Config` and `CERAFLAW_*` variables. No hard-coded paths.
- Error responses are `{"error": "<message for an operator>"}` with a proper status code.

### App (Flutter)

- `dart format lib test` and `flutter analyze` with no issues.
- Import `package:material_ui/material_ui.dart`, not `package:flutter/material.dart`.
- Get services from `AppScope.of(context)`; don't create API clients in widgets.
- Every screen has a widget test using `pumpApp` and `FakeBackend` from `test/helpers.dart`.

### Docs

- Update the docs your change affects in the same PR: API changes update
  `docs/api/openapi.yaml`; new features update `docs/product/user-stories.md`; new
  settings update `docs/operations/configuration.md`.
- Add an entry under `[Unreleased]` in `CHANGELOG.md` for anything a user would notice.
- Significant design decisions get an ADR in `docs/architecture/adr/`.
- Markdown is linted in CI (`markdownlint-cli2`) and links are checked.

## Checks to run before pushing

```bash
# backend
ruff check backend && (cd backend && python -m pytest)

# app
cd frontend && dart format lib test && flutter analyze && flutter test

# docs (optional, CI does this)
npx markdownlint-cli2 "**/*.md"
```

## Licence of contributions

CeraFlaw is licensed under [AGPL-3.0](LICENSE). By contributing you agree that your
contribution is released under the same licence.

## Model weights

YOLO weights (`*.pt`) live in `backend/models/`. `model_n.pt` is the default. If you
add or retrain a model, update [docs/ml/model-card.md](docs/ml/model-card.md).

## Reporting bugs and ideas

Use the issue templates. For security problems follow [SECURITY.md](SECURITY.md).

## Using Claude Code

The repository includes `CLAUDE.md` files and project skills in `.claude/`. See
[docs/claude-code.md](docs/claude-code.md).
