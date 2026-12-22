# Zero-to-One Engineering Delivery Plan

**Roles:** Engineering Manager & Technical Lead  
**Purpose:** Phased execution blueprint from initial customer discovery through production release.

---

## Phase Overview

```mermaid
flowchart LR
  P0["Phase 0: Discovery & BA"] --> P1["Phase 1: UI/UX & Architecture"]
  P1 --> P2["Phase 2: Core Backend & ML"]
  P2 --> P3["Phase 3: Adaptive Mobile & Desktop UI"]
  P3 --> P4["Phase 4: Hardening, QA & Release"]
```

## Sprint Breakdown

| Phase | Owner | Deliverables | Exit Gate |
|---|---|---|---|
| **Phase 0: Discovery** | Senior BA / PO | `business-analysis.md`, personas, user stories, verdict rules | Stakeholder sign-off on defect classes & verdicts |
| **Phase 1: Design & Arch** | UI/UX + Eng Mgr | `design-system.md`, `wireframes.md`, `security-architecture.md`, ADRs | Design review + threat model sign-off |
| **Phase 2: Backend & ML** | Tech Lead / ML Eng | Flask REST API, SQLite migrations, `inspect_image`, `/api/analytics/summary`, `/api/models`, `dataset_tools.py` | `ruff check .` + `pytest` 100% pass |
| **Phase 3: Multi-Platform App** | Flutter Eng | `AppShell` (Phone + Desktop/Web), Photo Spot-Check, Live Line, History CSV, Model Selector, iOS/Android scaffolds | `flutter analyze` 0 issues + `flutter test` on `390x844` & `1400x1000` |
| **Phase 4: Release & GTM** | CEO / PM / DevOps | `go-to-market.md`, `dataset-card.md`, `make demo`, smoke check against real YOLO weights | Live end-to-end demo verified |

---

## Definition of Done (DoD)

Every pull request must satisfy:

1. **Backend:** `ruff check .` clean and `python -m pytest` passing without mocks hiding real contract bugs.
2. **Frontend:** `dart format`, `flutter analyze` (0 warnings/errors), and `flutter test` passing on both phone and desktop viewports.
3. **Documentation:** API, database, and product docs updated in the same change.
4. **Demo Readiness:** `make demo` boots cleanly with zero manual environment tweaking.
