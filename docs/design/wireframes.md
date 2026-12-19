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
  SPOT -->|Tap region| DD["Defect Detail (sheet / dialog)"]
  HIST -->|Tap run| ID["Inspection Detail (sheet / dialog)"]
  HIST -->|Empty state| INSP
  DASH -->|First run| ONB["Onboarding: Try a sample check"]
  ONB --> SPOT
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
| CeraFlaw QC      [(v) Online] [R] |
+-----------------------------------+
| +-------------------------------+ |
| | AI Ceramic Tile Inspection    | |
| | [ Photo Spot-Check  ] 56dp    | |
| | [ Start Line Station] 56dp    | |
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
| | Verdict Mix                   | |
| | [##########////]              | |
| | (v) Pass 10  (x) Review/Fail 2 | |
| +-------------------------------+ |
| | Defect Distribution           | |
| | Tap a defect type for details | |
| | ^ Edge Chipping   3 (60%)  v  | |
| | [========          ]          | |
| | o Surface Defect  1 (20%)  v  | |
| | <> Line / Crack   1 (20%)  ^  | |
| |   20% of all defects. Tilt... | |
| +-------------------------------+ |
| | Recent Inspections  [View all]| |
| | SPOT-01 (60x60)     [(x)FAIL] | |
| +-------------------------------+ |
+-----------------------------------+
| [Dash] [Inspect] [History] [More] |
+-----------------------------------+
```

Legend: `(v)` check icon, `(!)` warning triangle, `(x)` cross icon; `^` triangle, `o` circle, `<>` diamond defect markers; `////` hatched bar segment.

**Phone, first run (no inspections yet)**

```text
+-----------------------------------+
| CeraFlaw QC      [(v) Online] [R] |
+-----------------------------------+
| | AI Ceramic Tile Inspection    | |
| +-------------------------------+ |
| | Get started                   | |
| | No inspections yet. KPIs and  | |
| | charts appear after run one.  | |
| | (1) Check the connection      | |
| | (2) Try the sample tile       | |
| | (3) Inspect real tiles        | |
| | [ Try a sample check ] 56dp   | |
| +-------------------------------+ |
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
|        | | Verdict Mix (pass vs review/fail, hatched)       | |
|        | +--------------------------------------------------+ |
|        | +--------------------------------------------------+ |
|        | | Defect Distribution (sorted, tap row to expand)  | |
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
| | [Take Photo] [Upload]   56dp  | |
| | [Try Sample Tile]             | |
| +-------------------------------+ |
| +-------------------------------+ |
| |#(x) Verdict: FAIL             | |
| |#Reject tile. Defect over the  | |
| |#limit. Pull the tile.         | |
| |#1 defect • 18 ms • model_n.pt | |
| | +---------------------------+ | |
| | |   Annotated Tile Image    | | |
| | |   [bbox: edge-chip 88%]   | | |
| | +---------------------------+ | |
| | [^ Edge Chipping: 1] [o ...:0]| |
| | Detected Regions              | |
| | Tap a region for details      | |
| | ^ edge-chipping            >  | |
| |   88% confidence • high sev.  | |
| +-------------------------------+ |
+-----------------------------------+
```

`#` is the 8 px verdict stripe on the banner's left edge.

**Defect Detail (tap a detected region)**: bottom sheet on phone, dialog on desktop.

```text
+-----------------------------------+
|              ----                 |
| Edge Chipping                     |
| ^  Model label: edge-chipping     |
| Confidence   [==========  ] 88%   |
| Severity     (x) HIGH             |
| Location(px) (10,10) to (80,80),  |
|              70 x 70              |
| --------------------------------- |
| What to check                     |
| Check the tile edges and corners  |
| for missing glaze or body.        |
| [            Close            ]   |
+-----------------------------------+
```

**Live Detection Screen (Desktop `>= 760 px` vs Phone `< 760 px`)**

- **Desktop:** `Row` -> 4:3 Live Video Feed (left, `flex: 3`) + `320 px` Stats & Finish Panel (right).
- **Phone:** `ListView` -> 4:3 Live Video Feed (top) + Stats Card + Full-width `Finish Inspection` button (bottom).
- **Stats card:** run-state chip with icon + word (`Counting` / `Stopped` / `Connecting`), one row per defect class with its marker shape and a `headlineSmall` count, `Total defects` row. `Finish Inspection` uses the 56 dp glove button.

---

### 2.3 History & CSV Export

- **Header:** Search by Batch ID + Filter `ChoiceChip`s (`All`, `Line Station`, `Spot Check`, `Defects / Fail`) + `Export CSV`, `Refresh`, `Clear` actions.
- **Phone:** Scrollable cards showing mode icon, Batch ID, tile size, timestamp, defect breakdown, and `VerdictBadge`.
- **Desktop:** Full `DataTable` with Batch ID, Mode, Tile Size, Started, Verdict, Edge Chipping, Surface Defects, Line/Crack, and Total. Rows are at least 48 dp tall.
- **Row tap (both):** opens Inspection Detail: verdict banner, mode and tile size, start/end time, per-class counts with markers, total.
- **Empty:** box icon, `No inspections yet`, one-line explanation, `Start an inspection` button (goes to Inspect > Photo Spot-Check).
- **Offline:** cloud-off icon, backend error text, hint to check More > Settings, `Retry` button.
- **No filter match:** filter-off icon, `No matching inspections`, hint to clear the search.

---

## 3. Accessibility Checks

`frontend/test/accessibility_test.dart` pumps each tab (Dashboard, Inspect with a spot-check result, History with PASS/REVIEW/FAIL rows, More) at 390x844 and 1400x1000 in light and dark themes, and asserts `androidTapTargetGuideline` (>= 48 dp) and `textContrastGuideline` (WCAG AA). `frontend/test/ui_feedback_test.dart` covers onboarding, the verdict mix and Pareto interaction, the defect and inspection detail views on both viewports, the History empty/offline states and the live run-state chip.
