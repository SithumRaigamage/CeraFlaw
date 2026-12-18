# Roadmap

This roadmap is a plan, not a promise. Items link to [user stories](user-stories.md).

## 1.0 (current)

Everything marked **Done** in the user stories: per-batch inspections, live view and
counts, production history, notes, settings, in-app manual, REST API, SQLite
storage, Docker image, CI and tagged multi-platform releases.

## 1.1: Reporting

- Filter and search history (CF-504)
- Export history to CSV (CF-505)
- Delete a single inspection (CF-506)
- Tiles inspected and defect rate per batch (CF-906)

## 1.2: Station setup without a terminal

- Bundle and auto-start the backend with the desktop app (CF-1007)
- Choose camera and counting line in Settings (CF-702)
- Configurable tile sizes (CF-205)
- Motion gating to save CPU when the line is idle (CF-908)

## 1.3: Operator feedback

- Defect threshold alerts (CF-305)
- Defect snapshots saved as evidence (CF-907)
- Link notes to inspections (CF-603)
- Defect trend charts (CF-507)

## 2.0 candidates

- API key authentication for shared networks (CF-1008)
- Multiple cameras or lines per backend
- Model metrics dashboard and a documented retraining pipeline
- Integration with a reject mechanism or plant MES
