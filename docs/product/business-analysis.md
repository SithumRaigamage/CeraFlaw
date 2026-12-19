# Business Analysis & User Flows (Zero to One)

**Role:** Senior Business Analyst & Product Owner  
**Scope:** End-to-end discovery, stakeholder analysis, AS-IS vs TO-BE workflows, use cases, and user journey diagrams for CeraFlaw.

---

## 1. Executive Problem Statement

Ceramic tile manufacturers and distributors lose **3%–7% of batch revenue** to undetected surface cracks, edge chipping, and glaze defects—or to inconsistent manual visual inspection caused by operator fatigue across 8-hour shifts.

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
| **Inspection Speed** | Fatigue-limited (~15–25 tiles/min) | Real-time AI (~17 ms/frame with `model_n.pt`) |
| **Mobile Spot-Checks** | Paper notes, no bounding-box proof | Phone camera / upload -> instant annotated verdict |
| **Batch Traceability** | Paper tally sheets | SQLite history + searchable Batch ID + CSV export |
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

| Condition | Verdict | Rationale |
|---|---|---|
| `total_defects == 0` | **PASS** | Tile meets visual QC standard |
| `line_crack_count > 0` OR `total_defects >= 2` OR `max_confidence >= 0.60` | **FAIL** | Structural crack or high-confidence/multiple defects |
| `total_defects == 1` AND `max_confidence < 0.60` | **REVIEW** | Borderline single surface/edge anomaly requiring human confirmation |
