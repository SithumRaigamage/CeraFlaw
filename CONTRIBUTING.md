# Contributing to CeraFlaw

## Branching

- `main` is the released, stable code. Nothing is pushed to it directly.
- `develop` is the integration branch. All work branches off `develop`.
- Name branches by type: `feature/<short-name>`, `fix/<short-name>`, `chore/<short-name>`, `docs/<short-name>`.
- Open a pull request into `develop`. CI must pass before merging.
- A release is a pull request from `develop` into `main`, tagged `vX.Y.Z`.

## Commits

Use short imperative messages, optionally with a type prefix
(`feat:`, `fix:`, `chore:`, `docs:`, `test:`, `refactor:`).

## Model weights

YOLO weights (`*.pt`) live in `backend/models/`. `model_n.pt` is the one the app loads.

## Checks to run locally

```bash
# backend
pip install -r backend/requirements.txt -r backend/requirements-dev.txt
ruff check backend
(cd backend && python -m pytest)

# frontend
cd frontend
flutter analyze
flutter test
```
