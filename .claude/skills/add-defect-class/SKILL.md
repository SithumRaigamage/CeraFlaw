---
name: add-defect-class
description: Add a new defect type (model class) to CeraFlaw across model config, detector, database, API, app and docs. Use when a retrained model adds a class or the user asks to detect a new kind of defect.
---

# Add a defect type

A defect type has a key (`snake_case`, for example `pinhole`), a model class label
(for example `pinhole`), and a count field `<key>_count`. Confirm all three with the
user, plus the model file that detects it, before editing.

1. **Model files**: the weights in `backend/models/` must output the class. Update `backend/models/classes.txt` so line N is the label for class ID N, matching the model. Never edit `.pt` files.
2. **Detector** (`backend/ceraflaw/detector.py`): add the key and label to `DEFECT_TYPES` and a BGR colour to `COLOURS`. Labels match by substring, so make sure the new label is not a substring of another.
3. **Worker** (`worker.py`): add the key to the zero `counts` dict.
4. **Database** (`db.py`): add a `<key>_count INTEGER NOT NULL DEFAULT 0` column to `SCHEMA` and `COLUMNS`, and write it in `finish_inspection`. Existing databases need a migration: add an `ALTER TABLE inspections ADD COLUMN ...` guarded by a `PRAGMA table_info` check, and a test that upgrades an old-schema database.
5. **Backend tests**: counter test for the new class in `test_detector.py`; update count dict assertions in `test_app.py`, `test_worker.py`, `test_db.py`; update `CLASSES` in `tests/conftest.py`.
6. **App**: add the field to `DefectCounts` (`fromJson`, `total`), rows on the Detecting screen, a column in History; update `FakeBackend.counts` and affected tests.
7. **Docs**: `docs/api/openapi.yaml` `Counts` and `Inspection` schemas; `docs/data/database.md`; `docs/ml/model-card.md` classes table; `docs/glossary.md`; `frontend/assets/manual.md`; README intro; `CHANGELOG.md`.
8. Run both test suites and the docs lint.
