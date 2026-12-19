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
  ID -->|Open REVIEW| RES["Resolve: Confirm PASS / FAIL + reason"]
  MORE --> THR["Verdict Thresholds"]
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
| | Defects     | | Open Reviews  | |
| |      5      | |  (!)  2       | |
| +-------------+ +---------------+ |
| +-------------------------------+ |
| | Verdict Mix                   | |
| | [########====////::]          | |
| | (v) Pass 8  (!) Review 2      | |
| | (x) Fail 1  (?) Incomplete 1  | |
| | |> 1 line run in progress     | |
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

Legend: `(v)` check icon, `(!)` warning triangle, `(x)` cross icon, `(?)` incomplete, `|>` running; `^` triangle, `o` circle, `<>` diamond defect markers; `====` lined, `////` hatched and `::` dotted bar segments.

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
- **Live verdict:** under the run-state chip, `[(!) Live verdict: REVIEW]`. When the run would FAIL, a red alert bar: `(report) This run will FAIL: the limit of 5 counted defects is reached. Check the line now.`
- **After Finish:** the screen closes and a SnackBar says `Batch LINE-A-01 saved: FAIL`.
- **Stats card:** run-state chip with icon + word (`Counting` / `Stopped` / `Connecting`), one row per defect class with its marker shape and a `headlineSmall` count, `Total defects` row. `Finish Inspection` uses the 56 dp glove button.

---

### 2.3 History & CSV Export

- **Header:** Search by Batch ID + Filter `ChoiceChip`s (`All`, `Needs review`, `Fail`, `Incomplete`, `Line Station`, `Spot Check`) + `Export CSV`, `Refresh`, `Clear` actions. `Needs review` shows open REVIEWs only; `Fail` shows FAIL only.
- **Phone:** Scrollable cards showing mode icon, Batch ID, tile size, timestamp, defect breakdown, and `VerdictBadge`.
- **Desktop:** Full `DataTable` with Batch ID, Mode, Tile Size, Started, Verdict, Edge Chipping, Surface Defects, Line/Crack, and Total. Rows are at least 48 dp tall.
- **Row tap (both):** opens Inspection Detail: verdict banner, mode and tile size, start/end time, rule version and model, per-class counts with markers, total. A resolved REVIEW adds "AI said REVIEW. Resolved as PASS by Ana on ..." and the reason.
- **Open REVIEW detail:**

```text
+-----------------------------------+
| Batch R-1                         |
| [(!) Verdict: REVIEW ...]         |
| Line station run • 30x30 cm       |
| Needs a decision                  |
| Check the tile by eye, then       |
| confirm. The AI verdict is kept.  |
| [(v) Confirm PASS] [(x) Confirm FAIL] |
+-----------------------------------+
        | tap
        v
+-----------------------------------+
| Mark as PASS?                     |
| Reason    [glaze vein, not crack] |
| Your name [Ana                  ] |
|              [Cancel] [Mark PASS] |
+-----------------------------------+
```

- **Empty:** box icon, `No inspections yet`, one-line explanation, `Start an inspection` button (goes to Inspect > Photo Spot-Check).
- **Offline:** cloud-off icon, backend error text, hint to check More > Settings, `Retry` button.
- **No filter match:** filter-off icon, `No matching inspections`, hint to clear the search.

### 2.4 Verdict Thresholds (More > Verdict Thresholds)

```text
+-----------------------------------+
| <  Verdict Thresholds             |
+-----------------------------------+
| Rules 2026.12-1         [Default] |
| FAIL at or above FAIL; operator   |
| check between REVIEW and FAIL.    |
| Detection     [--o----------] 25% |
| (!) REVIEW    [----o--------] 40% |
| (x) FAIL      [------o------] 60% |
| --------------------------------- |
| Any crack fails the tile    [ o]  |
| Line run fails at     [-]  5  [+] |
+-----------------------------------+
| [ Save ] 56dp  [ Reset to defaults ] |
| Changes apply to new inspections; |
| not while a line run is open.     |
+-----------------------------------+
```

- Save is enabled only when something changed and Detection ≤ REVIEW ≤ FAIL; otherwise an inline error shows. Reset asks for confirmation and is enabled only when values are customised. Backend errors (for example 409 while a run is open) show in a SnackBar.
- Phone and desktop share the layout; desktop centres it at a 640 px max width.

---

## 3. Accessibility Checks

`frontend/test/accessibility_test.dart` pumps each tab (Dashboard, Inspect with a spot-check result, History with PASS/REVIEW/FAIL rows, More) at 390x844 and 1400x1000 in light and dark themes, and asserts `androidTapTargetGuideline` (>= 48 dp) and `textContrastGuideline` (WCAG AA). `frontend/test/ui_feedback_test.dart` covers onboarding, the verdict mix and Pareto interaction, the defect and inspection detail views on both viewports, the History empty/offline states the live run-state chip, the REVIEW resolve flow, live verdict and alert, and the Verdict Thresholds screen (which also has its own tap-target and contrast checks on both viewports).
