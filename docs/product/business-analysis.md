# Business Analysis & User Flows (Zero to One)

**Role:** Senior Business Analyst & Product Owner  
**Scope:** End-to-end discovery, stakeholder analysis, AS-IS vs TO-BE workflows, use cases, and user journey diagrams for CeraFlaw.

---

## 1. Executive Problem Statement

Ceramic tile manufacturers and distributors lose **an estimated 3%–7% of batch revenue** (hypothesis; validate with customer data before using in marketing) to undetected surface cracks, edge chipping, and glaze defects—or to inconsistent manual visual inspection caused by operator fatigue across 8-hour shifts.

- **AS-IS (Manual / Legacy):** Inspectors stand beside a moving conveyor or sort pallets by eye, logging counts on paper clipboards or isolated spreadsheets. There is no photographic evidence, no consistent defect taxonomy, and no mobile tool for warehouse spot-checks.
- **TO-BE (CeraFlaw):** A unified AI inspection platform that pairs **fixed-camera conveyor line stations** with **mobile smartphone spot-checks**, producing instant `PASS` / `REVIEW` / `FAIL` verdicts, real-time defect counts, Pareto analytics, and exportable audit CSVs.

---

## 2. Stakeholder & Actor Map

```mermaid
flowchart LR
  subgraph Actors
    OP["Line Operator"]
    QC["Mobile QC Inspector"]
    SUP["Plant / QA Manager"]
    ENG["ML / Systems Admin"]
  end

  subgraph CeraFlaw["CeraFlaw Platform"]
    LINE["Live Line Station"]
    SPOT["Photo Spot-Check"]
    DASH["Analytics & History"]
    MOD["Model & Config Manager"]
  end

  OP --> LINE
  QC --> SPOT
  QC --> DASH
  SUP --> DASH
  ENG --> MOD
```

---

## 3. AS-IS vs TO-BE Process Comparison

| Dimension | AS-IS (Manual QC) | TO-BE (CeraFlaw) |
|---|---|---|
| **Inspection Speed** | Fatigue-limited (~15–25 tiles/min, estimate) | Real-time AI (indicative ~17 ms/frame with `model_n.pt` on desktop CPU; re-measure per machine) |
| **Mobile Spot-Checks** | Paper notes, no bounding-box proof | Phone camera / upload -> instant annotated verdict |
| **Batch Traceability** | Paper tally sheets | SQLite history + normalised batch ID search and batch view + CSV export endpoint (file save in the app is still open) |
| **Defect Taxonomy** | Subjective per inspector | Standardized: `edge-chipping`, `surface-defect`, `line/crack` |
| **Multi-Platform Access** | None (single PC) | iOS, Android, macOS, Windows, Linux, and Web |

---

## 4. End-to-End User Flow Diagrams

### 4.1 Mobile QC Inspector — Photo Spot-Check Flow

```mermaid
flowchart TD
  A["Open CeraFlaw on Phone"] --> B["Tap Inspect -> Photo Spot-Check"]
  B --> C["Enter Batch ID & Tile Size"]
  C --> D{"Choose Image Source"}
  D -->|Camera| E["Capture Tile Photo"]
  D -->|Gallery / File| F["Select Existing Photo"]
  D -->|Demo / Training| G["Tap Try Sample Tile"]
  E --> H["POST /api/inspect/image"]
  F --> H
  G --> H
  H --> I["YOLO Inference & Annotation"]
  I --> J{"Verdict"}
  J -->|0 defects| K["PASS (Green)"]
  J -->|1 low-conf defect| L["REVIEW (Amber)"]
  J -->|Crack or >=2 or high-conf| M["FAIL (Red)"]
  K --> N["Saved to Production History"]
  L --> N
  M --> N
```

### 4.2 Line Operator — Live Conveyor Inspection Flow

```mermaid
flowchart TD
  A["Open Inspect -> Live Line Station"] --> B["Enter Batch ID & Tile Size"]
  B --> C{"Video Source"}
  C -->|Physical Camera| D["Use Configured Station Camera"]
  C -->|Demo / No Camera| E["Toggle Demo Conveyor Video"]
  D --> F["POST /api/detection/start"]
  E --> F
  F --> G["Poll /status & /frame at 2 fps"]
  G --> H["Defects Tracked Across Counting Line"]
  H --> I["Operator Taps Finish Inspection"]
  I --> J["Confirm Dialog -> POST /api/detection/stop"]
  J --> K["Run Saved to History & Dashboard"]
```

### 4.3 QA Manager — Analytics & Audit Export Flow

```mermaid
flowchart LR
  A["Open Dashboard"] --> B["Review KPIs: Pass Rate, Total Defects, Top Defect"]
  B --> C["Inspect Pareto Distribution"]
  C --> D["Open History Tab"]
  D --> E["Filter by Batch ID / Mode / Fail"]
  E --> F["Tap Export CSV"]
  F --> G["Copy or Share Audit Report"]
```

---

## 5. Business Rules & Verdict Logic

Decided in [ADR 0010](../architecture/adr/0010-verdict-rules.md) and the [MVP+ scope](mvp-plus-scope.md). Rules apply in order after the photo quality gate and merging of overlapping boxes (IoU > 0.5). Thresholds are configurable: detection 0.25, review 0.40, fail 0.60.

| Order | Condition | Verdict | Rationale |
|---|---|---|---|
| 1 | Photo is blurred, badly exposed or does not show exactly one tile | **RETAKE** (not saved) | No verdict without a usable image |
| 2 | Line run did not finish (crash, power loss) | **INCOMPLETE** | Never report PASS for an unchecked run |
| 3 | Any defect (including crack) with confidence >= 0.60 | **FAIL** | High-confidence defect |
| 4 | Spot-check: 2 or more defects with confidence >= 0.40 | **FAIL** | Multiple defects |
| 4 | Line run: counted defects >= `CERAFLAW_RUN_FAIL_DEFECTS` (default 5) | **FAIL** | Interim batch rule until per-tile verdicts |
| 5 | Any crack with confidence 0.25 to < 0.60 | **REVIEW** | Possible structural crack; human confirms (set `CERAFLAW_CRACK_ALWAYS_FAILS=true` to FAIL instead) |
| 6 | Any other defect with confidence 0.40 to < 0.60 | **REVIEW** | Borderline anomaly |
| 7 | No defect, or only non-crack detections < 0.40 | **PASS** | Meets visual QC standard |

A supervisor can resolve a REVIEW to PASS or FAIL with a reason; the AI verdict is kept alongside the final verdict. Pass rate = PASS / (PASS + FAIL) on final verdicts; open REVIEW, INCOMPLETE and demo runs are reported separately.
