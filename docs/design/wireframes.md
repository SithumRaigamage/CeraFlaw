# Information Architecture & Screen Wireframes

**Role:** UI/UX Designer  
**Purpose:** Visual layout blueprints and navigation architecture for both **Phone (390x844)** and **Desktop/Tablet (1400x1000)** viewports.

---

## 1. Information Architecture

```mermaid
flowchart TD
  SHELL["AppShell (Adaptive Navigation)"]
  SHELL --> DASH["1. Dashboard"]
  SHELL --> INSP["2. Inspect Hub"]
  SHELL --> HIST["3. History & Export"]
  SHELL --> MORE["4. Models & Tools"]

  DASH -->|Quick Action| SPOT["Photo Spot-Check"]
  DASH -->|Quick Action| LINE["Live Line Station"]
  INSP --> SPOT
  INSP --> LINE
  LINE -->|Start| DET["Live Detection View"]
  MORE --> MOD["AI Model Selector"]
  MORE --> NOTES["Shift Notes"]
  MORE --> SET["Settings (URL / Theme)"]
  MORE --> MAN["Operator Manual"]
```

---

## 2. Screen Wireframes (Phone vs Desktop)

### 2.1 Dashboard

**Phone (`< 720 px`)**
```text
+-----------------------------------+
| CeraFlaw QC   [Connected] [Sync]  |
+-----------------------------------+
| +-------------------------------+ |
| | AI Ceramic Tile Inspection    | |
| | [Photo Spot-Check] [Live Line]| |
| +-------------------------------+ |
| +-------------+ +---------------+ |
| | Inspections | | Pass Rate     | |
| |     12      | |    83.3%      | |
| +-------------+ +---------------+ |
| +-------------+ +---------------+ |
| | Defects     | | Top Defect    | |
| |      5      | | edge chipping | |
| +-------------+ +---------------+ |
| +-------------------------------+ |
| | Defect Distribution           | |
| | Edge Chipping  [======    ] 3 | |
| | Surface Defect [===       ] 1 | |
| | Line / Crack   [===       ] 1 | |
| +-------------------------------+ |
| | Recent Inspections  [View all]| |
| | SPOT-01 (60x60)       [FAIL]  | |
| +-------------------------------+ |
+-----------------------------------+
| [Dash] [Inspect] [History] [More] |
+-----------------------------------+
```

**Desktop (`>= 720 px`)**
```text
+--------+------------------------------------------------------+
| [Logo] | CeraFlaw QC                      [Connected] [Sync]  |
|        +------------------------------------------------------+
| [Dash] | +--------------------------------------------------+ |
| [Insp] | | AI Ceramic Tile Inspection                       | |
| [Hist] | | [Photo Spot-Check]   [Start Line Station]        | |
| [More] | +--------------------------------------------------+ |
|        | +-----------+ +-----------+ +-----------+ +--------+ |
|        | |Inspections| | Pass Rate | |  Defects  | |  Top   | |
|        | +-----------+ +-----------+ +-----------+ +--------+ |
|        | +--------------------------------------------------+ |
|        | | Defect Distribution (Pareto Bars)                | |
|        | +--------------------------------------------------+ |
|        | +--------------------------------------------------+ |
|        | | Recent Inspections                               | |
|        | +--------------------------------------------------+ |
+--------+------------------------------------------------------+
```

---

### 2.2 Inspect Hub — Photo Spot-Check & Live Line

**Photo Spot-Check (Phone)**
```text
+-----------------------------------+
| Inspect                           |
| [Photo Spot-Check] | Live Line    |
+-----------------------------------+
| +-------------------------------+ |
| | Batch: [SPOT-01] Size: [60x60]| |
| | [Take Photo] [Upload] [Sample]| |
| +-------------------------------+ |
| +-------------------------------+ |
| | [!] Verdict: FAIL             | |
| | 1 defect • 18 ms • model_n.pt | |
| | +---------------------------+ | |
| | |   Annotated Tile Image    | | |
| | |   [bbox: edge-chip 88%]   | | |
| | +---------------------------+ | |
| | (1) Edge Chipping (0) Surface | |
| +-------------------------------+ |
+-----------------------------------+
```

**Live Detection Screen (Desktop `>= 760 px` vs Phone `< 760 px`)**
- **Desktop:** `Row` -> 4:3 Live Video Feed (left, `flex: 3`) + `320 px` Stats & Finish Panel (right).
- **Phone:** `ListView` -> 4:3 Live Video Feed (top) + Stats Card + Full-width `Finish Inspection` button (bottom).

---

### 2.3 History & CSV Export

- **Header:** Search by Batch ID + Filter `ChoiceChip`s (`All`, `Line Station`, `Spot Check`, `Defects / Fail`) + `Export CSV`, `Refresh`, `Clear` actions.
- **Phone:** Scrollable cards showing mode icon, Batch ID, tile size, timestamp, defect breakdown, and `VerdictBadge`.
- **Desktop:** Full `DataTable` with Batch ID, Mode, Tile Size, Started, Verdict, Edge Chipping, Surface Defects, Line/Crack, and Total.
