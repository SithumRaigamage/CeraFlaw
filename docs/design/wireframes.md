# Information Architecture & Screen Wireframes

**Role:** UI/UX Designer  
**Purpose:** Visual layout blueprints and navigation architecture for both **Phone (390x844)** and **Desktop/Tablet (1400x1000)** viewports.

Saved screenshots of the current screens are in [previews/README.md](previews/README.md).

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
  DASH -->|Shift handoff| HAND["Shift Handoff"]
  HIST -->|Batch view| BATCH["Batch View"]
  HIST -->|Deleted items| DEL["Deleted Items"]
  INSP --> SPOT
  INSP --> LINE
  LINE -->|Start| DET["Live Detection View"]
  SPOT -->|Tap region| DD["Defect Detail (sheet / dialog)"]
  HIST -->|Tap run| ID["Inspection Detail (sheet / dialog)"]
  HIST -->|Empty state| INSP
  DASH -->|First run| ONB["Onboarding: Try a sample check"]
  ONB --> SPOT
  ID -->|Open REVIEW| RES["Resolve: Confirm PASS / FAIL + reason"]
  ID --> EVI["Evidence image, Open batch, Delete"]
  MORE --> THR["Verdict Thresholds"]
  MORE --> MOD["AI Model Selector"]
  MORE --> NOTES["Shift Notes"]
  MORE --> SET["Settings (operator, API key, URL, theme)"]
  MORE --> MAN["Operator Manual"]
```

---

## 2. Screen Wireframes (Phone vs Desktop)

### 2.1 Dashboard

`[M]` is the app mark (`BrandMark`, a cracked tile inside viewfinder brackets). Phones show it at 32 dp beside the title; wide screens show it at 44 dp with the `CeraFlaw` wordmark at the top of the navigation rail, so the title bar carries text only.

The hero (`dashboard-hero`, `%` marks its steel-navy gradient field) greets the operator saved on the device (`Welcome back, Nimal`, or `Welcome to CeraFlaw` when none is saved). Its primary action is a white 56 dp button with navy text, the secondary a white-outlined 56 dp button. Phones stack them full width; wide screens put them on one row and show the mark at 112 dp on the right.

**Phone (`< 720 px`)**

```text
+-----------------------------------+
| [M] CeraFlaw QC  [(v) Online] [R] |
+-----------------------------------+
| +%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%+ |
| % Welcome back, Nimal           % |
| % AI Ceramic Tile Inspection    % |
| % Spot-check a photo or watch   % |
| % the line live.                % |
| % [##  Photo Spot-Check   ##]   % |
| % [   Start Line Station    ]   % |
| +%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%+ |
| +-------------------------------+ |
| | <> Shift handoff           >  | |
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
|  [M]   | CeraFlaw QC                      [Connected] [Sync]  |
|CeraFlaw+------------------------------------------------------+
| [Dash] | +%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%+ |
| [Insp] | % Welcome back, Nimal                     +------+ % |
| [Hist] | % AI Ceramic Tile Inspection              | [M]  | % |
| [More] | % [##Photo Spot-Check##] [Start Line Stn] |112dp | % |
|        | +%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%+ |
|        | +--------------------------------------------------+ |
|        | | <> Shift handoff                                > | |
|        | +--------------------------------------------------+ |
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
| | Operator: [Nimal            ]| |
| | Batch: [SPOT-01] Size: [60x60]| |
| | [######  Take Photo  ######]  | |
| | [       Upload Image       ]  | |
| | [     Try Sample Tile      ]  | |
| +-------------------------------+ |
| +-------------------------------+ |
| | [M] Ready for a tile photo    | |
| | No result yet. Take a photo,  | |
| | upload an image, or try the   | |
| | sample tile. Verdict and      | |
| | defect details appear here.   | |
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

`#` is the 8 px verdict stripe on the banner's left edge. Before the first result
the empty-state card (`spot-empty`) replaces the verdict card. All three Spot-Check
fields use outlined 56 dp boxes. A missing operator or backend error shows an
`errorContainer` card with an icon (`spot-error`).

On phones the three actions stack as full-width 56 dp buttons in priority order
(Take Photo, Upload Image, Try Sample Tile). On wide screens they sit on one row and
the whole Spot-Check column is centred at 880 px (`AppSizes.readableWidth`) so fields
and the result image do not stretch across a 1400 px window. The empty-state card
shows the app mark.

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
- **Phone:** 4:3 Live Video Feed + Stats Card scroll in the body; the full-width `Finish Inspection` button is pinned in a bottom bar above the system inset so it is always visible.
- **Live verdict:** under the run-state chip, `[(!) Live verdict: REVIEW]`. When the run would FAIL, a red alert bar: `(report) This run will FAIL: the limit of 5 counted defects is reached. Check the line now.`
- **After Finish:** the screen closes and a SnackBar says `Batch LINE-A-01 saved: FAIL`.
- **Stats card:** run-state chip with icon + word (`Counting` / `Stopped` / `Connecting`), one row per defect class with its marker shape, an 18 px label and a 28 px `headlineMedium` count, plus a `Total defects` row. `Finish Inspection` uses the 56 dp glove button. The waiting video area shows a camera-off icon and `Waiting for camera...` in white.

---

### 2.3 History & CSV Export

- **Header:** On phone the app bar title is the compact `History`; on desktop it is `Production History`. Search by Batch ID + filter `ChoiceChip`s (`All`, `Needs review`, `Fail`, `Incomplete`, `Line Station`, `Spot Check`) + `Show demo data` toggle (`FilterChip`) + `Export CSV`, `Refresh`, `Batch view`, `Deleted items` actions. `Needs review` shows open REVIEWs only; `Fail` shows FAIL only. Demo rows are excluded by default and load only when `Show demo data` is on. The app has no Clear-all action; purge stays backend-only with `CERAFLAW_ALLOW_PURGE`.
- **Phone:** Scrollable cards showing mode icon, Batch ID, tile size, `Spot check` or `Line` + timestamp + Resolved in the subtitle, defect breakdown, `• DEMO` label for demo rows, and `VerdictBadge`.
- **Desktop:** Full `DataTable` with Batch ID (with `• DEMO` when demo), Mode, Tile Size, Started, Verdict, Edge Chipping, Surface Defects, Line/Crack, and Total. Rows are at least 48 dp tall.
- **Row tap (both):** opens Inspection Detail: verdict banner, mode and tile size, operator/station/shift, start/end time, rule version and model, evidence image for a spot-check, `Open batch` and `Delete` actions, per-class counts with markers, total. A resolved REVIEW adds "AI said REVIEW. Resolved as PASS by Ana on ..." and the reason. Delete needs a reason and name, then the row moves to Deleted items.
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

- **Empty:** box icon, `No inspections yet`, one-line explanation, `Start an inspection` button (goes to Inspect > Photo Spot-Check) and the `Show demo data` toggle, so demo-only history can be opened.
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

### 2.5 More (Models & Tools)

```text
+-----------------------------------+
| Models & Tools                    |
+-----------------------------------+
| | AI Detection Model         (R)| |
| | (o) model_n.pt       [Active] | |
| | ( ) model_s.pt       [ Use  ] | |
| +-------------------------------+ |
| | Shift Notes                 > | |
| | Verdict Thresholds          > | |
| | Settings                    > | |
| | Operator Manual             > | |
| +-------------------------------+ |
| +%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%+ |
| % [M] CeraFlaw                  % |
| %     AI visual inspection for  % |
| %     ceramic tiles             % |
| %     Operator: Nimal           % |
| +%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%+ |
+-----------------------------------+
```

- Tools come first so phones reach them without scrolling; the About card
  (`about-card`) closes the list with the 64 dp mark and the operator saved on the device.
- Desktop centres the column at 880 px (`AppSizes.readableWidth`).

---

### 2.6 Launch screen

```text
+-----------------------------------+
|                                   |
|                                   |
|            [  glyph  ]            |
|            [ 160 dp  ]            |
|                                   |
|             CeraFlaw              |
|                                   |
+-----------------------------------+
```

- Solid splash navy `#1C3657` with the mark's glyph (brackets and tile, no icon
  background) centred at 160 dp. Android (11 and older layer-list, 12+ system splash),
  iOS (`LaunchScreen.storyboard`) and Web (`index.html`, removed on
  `flutter-first-frame`) draw this natively.
- `LaunchScreen` repeats it in Flutter while settings load, with `CeraFlaw` fading in
  below the glyph, so the hand-over does not jump. It is the only splash on macOS,
  Windows and Linux.

---

### 2.7 Settings (More > Settings)

- Full-width outlined fields centred at 640 px max width: Dark mode switch, Operator
  name, Station API key, Backend address.
- Each field has its own `Save` button below the input, aligned right and 56 dp tall
  (`gloveButtonStyle`) so labels and values are never squeezed on phone.
- A note says `Settings are saved on this device only.`

---

## 3. Accessibility Checks

`frontend/test/accessibility_test.dart` pumps each tab (Dashboard, Inspect with a spot-check result, History with PASS/REVIEW/FAIL rows, More) at 390x844 and 1400x1000 in light and dark themes, and asserts `androidTapTargetGuideline` (>= 48 dp) and `textContrastGuideline` (WCAG AA). `frontend/test/ui_feedback_test.dart` covers onboarding, the verdict mix and Pareto interaction, the defect and inspection detail views on both viewports, the History empty/offline states the live run-state chip, the REVIEW resolve flow, live verdict and alert, and the Verdict Thresholds screen (which also has its own tap-target and contrast checks on both viewports). `frontend/test/design_audit_test.dart` covers the guided Spot-Check empty state, pinned Finish control, Live Line error card, model Retry action, Settings field width and Save target size, and phone History mode label on both viewports. The Live Detection screen is also checked against the tap-target and contrast rules in both themes and viewports.
