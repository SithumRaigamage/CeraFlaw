# CeraFlaw Go-To-Market & Product Strategy

## Positioning

> **CeraFlaw** is an AI-powered ceramic tile quality-control platform that turns any factory conveyor camera—or a QC inspector's smartphone—into a real-time defect detection station.

## Target Customers (ICP)

1. **Mid-to-large ceramic tile manufacturers** (2–12 glazing/kiln lines) needing consistent 24/7 defect counting without \$50k+ proprietary vision hardware.
2. **Tile distributors, exporters, and building-material importers** who need mobile **Photo Spot-Check** verification at warehouses and receiving docks.
3. **Quality Assurance labs** benchmarking tile batches and exporting audit-ready CSV/batch reports.

## Why CeraFlaw Wins

- **Hybrid Mobile + Line Architecture**: Phones act as handheld spot-checkers *and* wireless line remotes, while fixed cameras handle high-speed conveyor lines.
- **Zero-Lock-In Hardware**: Runs on standard IP/RTSP/USB cameras, macOS/Windows/Linux workstations, iOS/Android phones, and browsers.
- **Actionable QC Verdicts**: Moves beyond raw bounding boxes to **PASS / REVIEW / FAIL** verdicts, Pareto defect analytics, and exportable batch history.

## Packaging & Pricing Model

| Tier | Target | Included |
|---|---|---|
| **Community (Open Source)** | Labs, students, single-line pilots | Local backend + Flutter desktop/mobile client, 3 defect classes, CSV export |
| **Plant Pro** (\$299 / line / mo) | Tile factories | Multi-line dashboard, custom plant model fine-tuning, automated shift PDF/CSV reports, PLC/reject webhook |
| **Enterprise Fleet** (Custom) | Multi-site manufacturers | On-prem / private cloud sync, SSO & audit logs, OTA model rollouts, SLA |

## 3-Minute Interview & Customer Demo Script

1. **Start in one command**: `make demo` (starts the Python API with `sample.mp4` demo stream + launches the Flutter app).
2. **Dashboard**: Show real-time KPIs (Inspections, Pass Rate, Defect Pareto, Recent Runs).
3. **Mobile Photo Spot-Check**: Open **Inspect → Photo Spot-Check**, snap or upload a real tile photo, and show the **PASS / REVIEW / FAIL** verdict, bounding-box overlay and latency (`model_n` 16.5 ms median on the M-series dev Mac). Known issue: the bundled **Try Sample Tile** image is refused as RETAKE (over-exposed) by the photo quality gate; use it only to show the RETAKE guidance.
4. **Live Line Station**: Switch to **Live Line Station**, toggle **Use built-in demo conveyor video**, start a batch, watch live defect counting, and finish to persist to SQLite.
5. **Model Switching & Export**: Open **More** to hot-swap between `model_n.pt` (fast) and `model_m.pt` (high accuracy), then export production history as CSV from **History**.
