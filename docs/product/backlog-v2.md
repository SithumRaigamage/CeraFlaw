# Backlog for CeraFlaw 2.0

New user stories for the next stage of the product: a mobile-first app, a much better dataset and model, a redesigned UI and the features that turn CeraFlaw into a complete product. The reasoning and the phased plan are in [v2 recommendations](v2-recommendations.md).

This backlog has **133 stories** in 15 epics (Must 62, Should 45, Could 26). Epic 25 is the MVP+ release scoped in [MVP+ scope](mvp-plus-scope.md); build it first. It continues the numbering of [user stories](user-stories.md), which holds the 1.x stories (epics 1 to 10). Stories start as **To do**. When a story is built, move it into `user-stories.md` with its status, or update its status here.

Personas are described in [personas](personas.md). Format and conventions follow the `write-user-story` skill.

## Product audit and sprint scope (2026-12-19)

**Role:** Senior Business Analyst and Product Owner.
**Goal audited:** a product that is ready to sell as a mobile plus desktop ceramic tile QC tool.

The 1.x stories and the 2.0 backlog cover the product well from end to end: line
inspection, photo spot-check, history, mobile foundation, accounts, dataset, model,
reporting, alerts, security and localisation. They were not a release plan: 62 stories
were Must and no Must list can be built in one sprint. This section records the gaps
found, the edge cases missing from the rules, and the sprint slices that turn the
backlog into a buildable plan.

### Audit findings

| # | Finding | Fix in this file |
|---|---|---|
| G1 | 62 Must stories are not sequenced, so the next sprint is not clear. | Sprint 1 and Sprint 2 below, each with Must / Should / Could and acceptance criteria. |
| G2 | Epic 25 status was out of date. Now CF-2501 to CF-2509 are Done (2026-12-22). | Story statuses updated to match the code; the open app parts stay in Sprint 1 below. |
| G3 | CF-1602 says a tile fails on "any defect above the severity threshold", which disagrees with ADR 0010 (rule order, box merge, crack rule). | CF-1602 now refers to `verdict.py` and CF-2501. |
| G4 | No story lets a supervisor override a RETAKE (for example a dark glaze that looks under-exposed), so a good photo can be blocked with no path forward. | New CF-2511 (Could in Sprint 1). |
| G5 | No story covers licence and store readiness. Ultralytics weights are AGPL-3.0 unless a commercial licence is bought, and the app stores need metadata, privacy declarations and signed builds. This blocks sale, not just code. | New CF-2510 (Must in Sprint 2). |
| G6 | The desktop product still needs a terminal to start the backend and has no backup, so it is not yet sellable to a plant PC. CF-1007, CF-2105 and CF-2308 exist but sit outside any release slice. | Put in Sprint 2 Must. |
| G7 | The jobs that make a mobile product trustworthy are the API key (CF-2509) and the offline queue (CF-1107). CF-2509 is in Sprint 1; CF-1107 needs its own slice after the Epic 25 schema lands. | CF-2509 in Sprint 1, CF-1107 as Sprint 2 Should. |
| G8 | Existing history rows were saved before batch normalisation and with an old verdict rule. A naive migration can merge two real batches or re-label old records. | New rule B9 and B10, and CF-2504 acceptance criterion. |
| G9 | Mobile performance and failure limits are missing from acceptance criteria (spot-check time, upload limit, offline error). | Added to Sprint 1 and Sprint 2 criteria. |
| G10 | No story for station clock drift, but shifts, handoffs and exports rely on the station's clock. | New rule S14, added to CF-2505 criteria. |

### Edge cases added to the verdict, handoff and batch rules

These extend the tables in [MVP+ scope](mvp-plus-scope.md) section 2.

#### PASS / REVIEW / FAIL rules

| # | Edge case | Rule |
|---|---|---|
| V15 | Confidence exactly at `review_conf` (0.40). | A non-crack at 0.40 counts as a review-level defect: one is REVIEW, two are FAIL. A non-crack below 0.40 is ignored for the verdict. Crack bounds stay 0.25 to < 0.60 = REVIEW, >= 0.60 = FAIL. |
| V16 | Thresholds or model change while a line run is in progress. | The run keeps the thresholds and model recorded at start; the final verdict uses those saved values, and the change is noted in the record. |
| V17 | A line run stops (by button, crash or camera error) after zero frames were processed. | Status INCOMPLETE, never PASS. A run with zero inspected frames cannot have a PASS verdict. |
| V18 | The model fails to load, the class file is missing or the classes do not match the model. | Return an error with no verdict and save nothing. Never fall back to PASS. |
| V19 | A crack is seen in several frames of the same defect with different confidences. | The tracker keeps one defect and the highest confidence seen (not the last frame). |
| V20 | One defect is split into two boxes of the same class with IoU between 0.3 and 0.5. | Merge same-class boxes with IoU >= 0.3 or one box mostly inside another, so one long crack does not count as two and force FAIL. |
| V21 | A reviewed record is resolved PASS, then new evidence arrives on the same batch. | Resolution is kept, but the batch disposition is recalculated; a supervisor can reopen the resolution with a reason and the change is logged. |
| V22 | Corrupt, unreadable, truncated, animated or very small (< 320 px) image upload. | Return RETAKE or a 400 error with a plain message; nothing is saved. |
| V23 | A demo row saved before the `is_demo` column existed, or saved by an old client with no flag. | Treat unknown source in old rows as production; demo rows are identified by `source_type` and can be marked by a supervisor. |
| V24 | A run is taken over at shift change. | Final verdict uses the start thresholds and covers the whole run; operator change time is stored so the run can be split by operator for reports. |
| V25 | A supervisor needs to accept a photo the quality gate rejected (for example a dark glaze looks under-exposed). | Only a supervisor can continue; the record is saved with an override flag, who, when, the original gate reason and the new verdict. Never silent. |

#### Shift handoffs

| # | Edge case | Rule |
|---|---|---|
| S9 | One run spans two or three shifts. | The run belongs to the shift in which it started; each later handoff shows it as a carry-over, not as a new inspection. |
| S10 | Open REVIEWs are older than the last shift. | Every open REVIEW appears on each handoff until resolved, with its age in shifts. |
| S11 | A shift has no inspections (line stopped, holiday). | Handoff still opens and shows "No inspections this shift" with the shift name and dates. |
| S12 | Handoff is viewed while the backend is offline or after a restart. | Handoff is built from stored records on any device and does not depend on a live event or the previous operator's app. |
| S13 | Operator name is missing or changed mid-shift. | Name is required before a shift starts; a change requires the new name and logs the time, and old records keep the old name. |
| S14 | Station clock drifts or a daylight-saving jump occurs. | Station warns when its clock differs from a time source by more than a few minutes; shifts use the configured time zone and stored shift names, so history is not re-tagged. |
| S15 | Notes have no author, or a safety issue is left in a note. | Notes store author and time; notes are shown on the handoff, and a "carry over" flag keeps an unresolved note on every later handoff. |

#### Batch traceability

| # | Edge case | Rule |
|---|---|---|
| B9 | Non-breaking spaces, zero-width characters or tabs in a pasted batch ID. | Remove all whitespace and invisible characters, trim, upper-case and collapse inner spaces before saving. |
| B10 | History rows saved before normalisation (for example `b-001` and `B-001` both exist). | Do not rewrite old rows automatically. Search and batch view match on the normalised ID, and a supervisor can merge duplicates with a logged correction. |
| B11 | A batch has records from more than one line, station, shift or day. | Batch view groups by line, station, shift and day, and the batch disposition covers all of them. |
| B12 | A new spot-check or run is added to a batch that was already finished or shipped. | Allowed; the disposition is recalculated and the change is recorded (who, when, record ID). |
| B13 | A batch has only demo or soft-deleted records. | Excluded from production counts; the batch view shows "No production records" instead of PASS. |
| B14 | A batch ID contains `/`, `..`, quotes or is very long. | Reject at input with a clear message; IDs used in URLs and file paths are encoded and validated on the server. |
| B15 | An exported report is used months later in a customer claim. | Report includes record IDs, rule version, model name and checksum, and the export time; later corrections do not silently change the saved file. |

### Sprint 1 (next two weeks): close MVP+ — "a verdict you can sell"

Goal: every PASS, REVIEW and FAIL is trustworthy and traceable to a batch, shift, person and model, on desktop and on a phone that controls a station.

**Status (2026-12-22):** All Sprint 1 Must stories are Done: CF-2502 and CF-2504 to CF-2509, backend and app, with tests at 390x844 and 1400x1000. The last app parts closed on 2026-12-22: batch merge and batch ID correction, the clock-drift warning, marking old demo rows, and handoffs saved at shift end. The API key was already in secure storage. Sprint 1 Should and Could stories keep their own status below.

#### Must

**CF-2502 Photo quality gate and no-false-PASS check** — Done. Acceptance criteria:

- Given a jpeg, png or heic photo that is blurred, too dark, over-exposed or has no tile, when it is posted to `/api/inspect/image`, then the API returns `RETAKE` with a plain reason and saves nothing (V1, V6, V22).
- Given a run starts and processes zero frames before stop, crash or camera error, then it is saved as `incomplete`, never `pass` (V17).
- Given the model cannot load or classes do not match, then the API returns an error and no verdict (V18).
- Given an upload over `CERAFLAW_MAX_UPLOAD_MB` (default 20), then the API returns 413 with a message.
- Uploads accept JPEG, PNG and HEIC with EXIF rotation applied (V13).

**CF-2504 Normalised batch IDs and a batch view** (add B9, B10, B11, B12, B13, B14)

- Given `b-001` with a trailing space, `B-001` and a value with a non-breaking space, when saved, then they all become `B-001`; optional `CERAFLAW_BATCH_PATTERN` rejects a bad ID with a message (B1, B9).
- Given two old rows with different case, when I search either spelling, then both appear; nothing is rewritten silently, and a supervisor can merge them with a logged correction (B10).
- Given `GET /api/batches/{id}`, then it returns all production records grouped by station, line, shift and day, counts by verdict, and one disposition: worst final verdict with open REVIEWs shown (B2, B11).
- Given a new record is added to a finished batch, then the disposition is recalculated and the addition is logged (B12).
- Given a batch has only demo or deleted records, then it shows "No production records" (B13).
- Given a batch ID with `/`, `..` or over the length limit, then it is rejected at input and encoded in URLs (B14).
- Given a batch exists with another tile size, when I start a new run, then I see a warning and must confirm (B3).
- History search by batch ID and date range queries the whole database with pagination (B7).

**CF-2505 Operator, station and shift on every record** (add S13, S14)

- Given I have no operator name saved, when I start a shift, then I must enter one; it is sent with every inspection and can be changed mid-shift with the change time logged (S6, S13).
- Given `CERAFLAW_STATION_NAME` and `CERAFLAW_TIMEZONE` are set, then every line run stores the station and spot-checks store the device name (S3).
- Given `CERAFLAW_SHIFTS` (default `A=06:00-14:00,B=14:00-22:00,C=22:00-06:00`), then an overnight shift is assigned by its start date and history is never re-tagged when the setting changes (S2, S8).
- Given the station clock differs from a reference by more than 5 minutes, then the app shows a warning (S14).

**CF-2506 Shift handoff summary** (add S9 to S12, S15)

- Given the last shift had records, then the Handoff screen shows inspections by verdict, defects by type, open REVIEWs (including older ones with age in shifts), INCOMPLETE runs, any running run, and notes with author and time (S4, S10, S15).
- Given a run is still running, then I can take it over (operator change logged with time) or finish it; the run stays with its start shift (S1, S9).
- Given the last shift had no records, then the screen shows "No inspections this shift" with the shift name and dates, not an error (S11).
- Given the backend restarted, then the handoff is rebuilt from stored records on any device (S12).
- Reachable from the Dashboard on phone and desktop; the summary is generated at shift end even if nobody opens it (S7).

**CF-2507 Evidence and demo separation**

- Given a saved spot-check, then its annotated JPEG is stored under the data folder and served by `GET /api/inspections/{id}/image`; History opens it (B8).
- Given a sample tile, demo video or training run, then it is saved with `is_demo = true` and excluded from KPIs, batch views and exports unless "Show demo data" is on (V14); a supervisor can mark an old demo row (V23).
- Given a demo row is shown in the list, then it has a clear DEMO badge.

**CF-2508 Protect history from loss** (add B15)

- Given I delete one record with a reason, then it moves to Deleted items for 30 days and can be restored (B6, CF-506).
- Given "Clear all history", then it is gone from History and only works with `CERAFLAW_ALLOW_PURGE=true`, after an automatic CSV export.
- Given I correct a batch ID, then the old value and who changed it are kept (B5).
- Given an exported report, then it contains record IDs, rule version, model name and checksum, and export time (B15).

**CF-2509 API key for station access**

- Given `CERAFLAW_API_KEY` is set, then every `/api/*` route except `/api/health` returns 401 without a matching `X-API-Key` header.
- Given a correct key, then the app sends it on every request from Settings; on mobile it is kept in secure storage.
- The key is never written to logs, exports or history.

#### Should

| ID | Story | Acceptance criteria |
|---|---|---|
| CF-505 / CF-1805 | Export CSV to a file | Given filtered history, when I tap Export, then a CSV file is saved or shared with the visible rows and all fields: UTC and local time, AI and final verdict, operator, shift, station, model, rule version; demo and deleted rows excluded. |
| CF-603 / S5 | Notes on the backend | Given I add a note during or after a run, when I save it, then it is stored through `/api/notes` with author and time, is visible on every device, and can link to a batch or inspection and appear on the handoff. |
| CF-1709 | Empty, loading and error states | Given an empty list, loading state or failed request, then the screen shows a designed state with a retry action, tested at 390x844 and 1400x1000. |

#### Could

| ID | Story | Acceptance criteria |
|---|---|---|
| CF-2511 | Override a RETAKE with a reason | Given a photo is blocked by the quality gate, then a supervisor can continue with a reason; the record is saved with the override, who, when and the gate's original reason. Never silent (V25). |
| CF-305 | Defect limit banner and sound | Given a threshold is set and a run passes it, then the app shows a banner and plays a sound once. |
| CF-1209 | Scan batch barcode or QR | Given I scan a code, then the normalised batch ID is filled and checked against `CERAFLAW_BATCH_PATTERN`. |

#### Won't in Sprint 1

Sign-in, cloud sync, on-device model, tile counting, per-tile verdicts, MLOps
registry, PLC/MES, fleet management.

### Sprint 2 (following two weeks): "sellable desktop and mobile foundation"

Goal: a plant can install it without a terminal, and a phone can connect safely to a station.

| Priority | ID | Story | Acceptance criteria |
|---|---|---|---|
| Must | CF-1007 / CF-2105 | Desktop installer and backend service | Given I install the desktop release, then the bundled backend starts with the app (or as a system service) and stops on quit; a power cut restarts it. |
| Must | CF-2308 | Backup and restore (done) | Nightly backups of the database and images with 30-day retention; restore is documented and tested each release. |
| Must | CF-2201 | Encrypted connections | TLS for cloud/on-prem; stations use TLS or a pinned certificate on the LAN. |
| Must | CF-2206 | Dependency and secret scanning (done) | CI runs pip-audit, dart pub outdated, CodeQL and secret scanning; fails on high-severity findings. |
| Must | CF-2510 | Release licence and store readiness | Written licence decision for Ultralytics weights (commercial licence, AGPL release or another detector) recorded in an ADR; dependency licence list; signed iOS/Android/desktop builds; store metadata, privacy declaration and screenshots ready. |
| Must | CF-1101 / CF-1102 / CF-1103 | Mobile app shell | Signed iOS and Android builds from the same tag; bottom navigation on phones, side rail over 840 px; widget tests at phone, tablet and desktop. |
| Should | CF-1107 | Offline queue for phone spot-checks | Offline spot-checks are saved on the device as Pending sync, upload automatically when the station returns, and conflicts are shown. |
| Should | CF-1601 / CF-1602 | Tile count and per-tile verdict | Each tile gets an ID and a verdict from `verdict.py`; batch shows defect rate; replaces the interim line-run rule (V11). |
| Should | CF-1604 | Stronger tracker | ByteTrack or BoT-SORT reduces double counts by at least 50% on reference videos. |
| Should | CF-1804 (lite) | Batch report PDF | One page per batch with disposition, verdict mix, defect counts, evidence images, model and rule version. |
| Could | CF-1705 / CF-1706 | Colour-blind-safe colours, glove-sized targets | Defect classes pass a colour-blind simulation and carry icons; primary actions are at least 56 dp. |

### Definition of Ready for any story in this backlog

A story can enter a sprint only when it has: a persona and benefit, acceptance criteria in
Given / When / Then form with at least one failure or edge path, the API and schema impact
named, the docs that must change listed, and a test path that needs no camera, real model,
network or display.

## Epics

| Epic | Goal | Stories |
|---|---|---|
| [11. Mobile app foundation](#epic-11-mobile-app-foundation) | Make the phone and tablet the primary way to use CeraFlaw, from one Flutter codebase. | 10 |
| [12. On-device inspection with the phone camera](#epic-12-on-device-inspection-with-the-phone-camera) | Let a phone inspect tiles by itself, offline, for spot checks, warehouse and returns. | 9 |
| [13. Accounts, roles and cloud sync](#epic-13-accounts-roles-and-cloud-sync) | Give every user an identity and keep data safe and in sync across devices and sites. | 9 |
| [14. Dataset collection and labelling](#epic-14-dataset-collection-and-labelling) | Build a large, well-labelled, versioned dataset that keeps growing from real use. | 12 |
| [15. Model training, evaluation and MLOps](#epic-15-model-training-evaluation-and-mlops) | Train, compare, approve and ship models safely and repeatably. | 10 |
| [16. Detection quality and tile-level results](#epic-16-detection-quality-and-tile-level-results) | Turn raw detections into reliable per-tile verdicts and measurements. | 10 |
| [17. UI and UX redesign](#epic-17-ui-and-ux-redesign) | A modern, consistent, factory-friendly interface that is easy to learn. | 11 |
| [18. Reporting and analytics](#epic-18-reporting-and-analytics) | Turn inspection data into decisions. | 9 |
| [19. Alerts and notifications](#epic-19-alerts-and-notifications) | Tell the right people about problems in time to act. | 7 |
| [20. Integrations](#epic-20-integrations) | Fit CeraFlaw into the factory's existing systems. | 6 |
| [21. Multi-line operations and fleet management](#epic-21-multi-line-operations-and-fleet-management) | Run many stations across lines and plants with little effort. | 6 |
| [22. Security, privacy and compliance](#epic-22-security-privacy-and-compliance) | Protect data and meet the expectations of industrial customers. | 7 |
| [23. Reliability, observability and performance](#epic-23-reliability-observability-and-performance) | Keep the system fast, healthy and easy to diagnose. | 8 |
| [24. Localisation, help and support](#epic-24-localisation-help-and-support) | Make CeraFlaw usable by every operator and easy to get help with. | 8 |
| [25. Verdict integrity and traceability](#epic-25-verdict-integrity-and-traceability) | Make every verdict trustworthy and traceable (MVP+ release). | 9 |

## Summary

| ID | Story | Persona | Priority |
|---|---|---|---|
| CF-1101 | Install CeraFlaw on iOS and Android | Field inspector | Must |
| CF-1102 | Phone-first navigation | Inspector | Must |
| CF-1103 | Adaptive layouts for tablet, desktop and web | Supervisor | Must |
| CF-1104 | Find line stations on the local network | Inspector | Must |
| CF-1105 | Control a line station from my phone | Inspector | Must |
| CF-1106 | Smooth live view on mobile | Inspector | Should |
| CF-1107 | Work offline and sync later | Field inspector | Must |
| CF-1108 | Keep the screen awake during inspections | Inspector | Should |
| CF-1109 | Dark, light and high-contrast themes on mobile | Inspector | Could |
| CF-1110 | Haptic and sound feedback | Inspector | Could |
| CF-1201 | Run the defect model on the phone | Field inspector | Must |
| CF-1202 | Inspect a single tile with a photo | Field inspector | Must |
| CF-1203 | Scan a batch tile by tile | Field inspector | Must |
| CF-1204 | Import photos from the gallery | Supervisor | Should |
| CF-1205 | Torch and capture guidance | Field inspector | Should |
| CF-1206 | Measure defect size | Supervisor | Could |
| CF-1207 | Manual correction on the phone | Field inspector | Must |
| CF-1208 | Choose model quality vs speed | Field inspector | Could |
| CF-1209 | Barcode or QR batch lookup | Field inspector | Should |
| CF-1301 | Sign in | Inspector | Must |
| CF-1302 | Roles and permissions | Admin | Must |
| CF-1303 | Organisation, plants and lines | Admin | Must |
| CF-1304 | Invite and manage users | Admin | Must |
| CF-1305 | Cloud sync of inspections | Supervisor | Must |
| CF-1306 | Cloud storage for defect images | Supervisor | Should |
| CF-1307 | On-premise deployment option | Plant manager | Should |
| CF-1308 | Sign in to a station with my phone | Inspector | Could |
| CF-1309 | Profile and preferences | Inspector | Could |
| CF-1401 | Dataset card for the current data | ML engineer | Must |
| CF-1402 | Defect taxonomy and labelling guide | ML engineer | Must |
| CF-1403 | Capture training images from stations | ML engineer | Must |
| CF-1404 | Flag misses and false alarms from the app | Inspector | Must |
| CF-1405 | Labelling tool integration | Annotator | Must |
| CF-1406 | Review and agreement checks | ML engineer | Should |
| CF-1407 | Versioned datasets | ML engineer | Must |
| CF-1408 | Frozen test set | ML engineer | Must |
| CF-1409 | Defect-free negatives | ML engineer | Should |
| CF-1410 | Active learning queue | ML engineer | Should |
| CF-1411 | Augmentation and synthetic defects | ML engineer | Could |
| CF-1412 | Privacy filter for captured images | Plant manager | Should |
| CF-1413 | Import open tile defect datasets | ML engineer | Should |
| CF-1414 | Extended defect taxonomy (v2) | ML engineer | Should |
| CF-1501 | Reproducible training pipeline | ML engineer | Must |
| CF-1502 | Evaluate against the frozen test set | ML engineer | Must |
| CF-1503 | Per-tile recall on recorded line video | ML engineer | Must |
| CF-1504 | Try current YOLO families | ML engineer | Should |
| CF-1505 | Model registry | ML engineer | Must |
| CF-1506 | Approval gate before release | Plant manager | Must |
| CF-1507 | Over-the-air model updates | Maintainer | Should |
| CF-1508 | Export for mobile | ML engineer | Must |
| CF-1509 | Shadow and A/B testing | ML engineer | Could |
| CF-1510 | Drift monitoring | ML engineer | Could |
| CF-1511 | RF-DETR detector support | ML engineer | Should |
| CF-1512 | Cloud and local training notebooks | ML engineer | Should |
| CF-1601 | Detect and count tiles | Supervisor | Must |
| CF-1602 | Per-tile pass/fail verdict | Supervisor | Must |
| CF-1603 | Tile grading | Plant manager | Should |
| CF-1604 | Stronger tracker | ML engineer | Must |
| CF-1605 | Guided station calibration | Maintainer | Should |
| CF-1606 | Per-product confidence thresholds | ML engineer | Should |
| CF-1607 | Motion gating | Maintainer | Should |
| CF-1608 | GPU and accelerator support | Maintainer | Could |
| CF-1609 | Multiple cameras per tile | Plant manager | Could |
| CF-1610 | Higher-resolution station feed for hairline cracks | ML engineer | Should |
| CF-1611 | Show any number of defect types | Inspector | Should |
| CF-1701 | Design system | Inspector | Must |
| CF-1702 | Home dashboard | Supervisor | Must |
| CF-1703 | Glanceable live inspection screen | Inspector | Must |
| CF-1704 | Tap a defect to inspect it | Inspector | Should |
| CF-1705 | Colour-blind-safe defect colours | Inspector | Should |
| CF-1706 | Large touch targets for gloves | Inspector | Should |
| CF-1707 | Onboarding tour | Inspector | Should |
| CF-1708 | Accessibility | Inspector | Should |
| CF-1709 | Empty, loading and error states | Inspector | Must |
| CF-1710 | Search everywhere | Supervisor | Could |
| CF-1711 | App branding refresh | Plant manager | Could |
| CF-1801 | Defect trend charts | Supervisor | Must |
| CF-1802 | Defect Pareto | Plant manager | Should |
| CF-1803 | Shift report | Supervisor | Should |
| CF-1804 | Batch report PDF | Supervisor | Must |
| CF-1805 | CSV and Excel export | Supervisor | Must |
| CF-1806 | Scheduled email reports | Plant manager | Could |
| CF-1807 | Compare lines and products | Plant manager | Should |
| CF-1808 | Correlate with production parameters | Plant manager | Could |
| CF-1809 | Web dashboard | Plant manager | Should |
| CF-1901 | Push notifications | Supervisor | Must |
| CF-1902 | Defect rate threshold alerts | Supervisor | Must |
| CF-1903 | Defect type spike alerts | Supervisor | Should |
| CF-1904 | Station health alerts | Maintainer | Must |
| CF-1905 | Alert inbox and acknowledgement | Supervisor | Should |
| CF-1906 | Quiet hours and preferences | Supervisor | Could |
| CF-1907 | Line stack-light output | Plant manager | Could |
| CF-2001 | Reject signal to the line | Plant manager | Should |
| CF-2002 | Import batches from MES/ERP | Supervisor | Should |
| CF-2003 | Webhooks | Maintainer | Should |
| CF-2004 | Versioned public API | Maintainer | Must |
| CF-2005 | Spreadsheet and BI connectors | Plant manager | Could |
| CF-2006 | Customer quality portal links | Supervisor | Could |
| CF-2101 | Station registry and status | Maintainer | Must |
| CF-2102 | Remote station configuration | Maintainer | Should |
| CF-2103 | Multiple cameras per backend | Maintainer | Should |
| CF-2104 | Station software updates | Maintainer | Could |
| CF-2105 | Backend packaged as a service | Maintainer | Must |
| CF-2106 | Line and shift configuration | Admin | Should |
| CF-2201 | Encrypted connections | Admin | Must |
| CF-2202 | Audit log | Admin | Must |
| CF-2203 | Data retention policies | Admin | Should |
| CF-2204 | Soft delete and restore | Supervisor | Should |
| CF-2205 | Secure model files | Maintainer | Should |
| CF-2206 | Dependency and secret scanning | Maintainer | Must |
| CF-2207 | GDPR-ready data handling | Admin | Could |
| CF-2301 | Structured logs and log viewer | Maintainer | Should |
| CF-2302 | Metrics endpoint | Maintainer | Should |
| CF-2303 | Crash reporting | Maintainer | Must |
| CF-2304 | Resilient inspections | Inspector | Must |
| CF-2305 | Database migrations | Maintainer | Must |
| CF-2306 | Performance budget in CI | ML engineer | Could |
| CF-2307 | End-to-end tests | Maintainer | Should |
| CF-2308 | Backup and restore | Admin | Must |
| CF-2401 | Sinhala and Tamil translations | Inspector | Must |
| CF-2402 | More languages | Plant manager | Could |
| CF-2403 | Local units and formats | Supervisor | Should |
| CF-2404 | Searchable in-app help | Inspector | Should |
| CF-2405 | Contextual help | Inspector | Could |
| CF-2406 | Send feedback and support requests | Inspector | Should |
| CF-2407 | Release notes in the app | Inspector | Could |
| CF-2408 | Training mode | Supervisor | Should |
| CF-2501 | One verdict engine with stored provenance | Supervisor | Must |
| CF-2502 | Never report PASS for a run or photo that was not inspected | Supervisor | Must |
| CF-2503 | Resolve REVIEW results | Supervisor | Must |
| CF-2504 | Normalised batch IDs and a batch view | Supervisor | Must |
| CF-2505 | Operator, station and shift on every record | Supervisor | Must |
| CF-2506 | Shift handoff summary | Inspector | Must |
| CF-2507 | Evidence and demo separation for spot-checks | Supervisor | Must |
| CF-2508 | Protect history from loss | Supervisor | Must |
| CF-2509 | API key for station access | Maintainer | Must |
| CF-2510 | Release licence and store readiness | Plant manager | Must |
| CF-2511 | Override a RETAKE with a reason | Supervisor | Could |

---

## Epic 11: Mobile app foundation

Make the phone and tablet the primary way to use CeraFlaw, from one Flutter codebase.

### CF-1101 Install CeraFlaw on iOS and Android

**As a** Field inspector, **I want** to install CeraFlaw from the App Store and Google Play, **so that** I can use it on the phone I already carry.

*Priority:* Must · *Status:* To do

- Given a supported phone (iOS 16+, Android 10+), when I install from the store, then the app opens to onboarding.
- The release pipeline builds signed iOS and Android packages from the same tag as desktop.

### CF-1102 Phone-first navigation

**As an** Inspector, **I want** a bottom navigation bar with Home, Inspect, History, Alerts and More, **so that** I reach every main task with one thumb.

*Priority:* Must · *Status:* To do

- Given a phone-width screen, then the bottom bar shows five destinations and the current one is highlighted.
- Back navigation follows platform conventions (swipe on iOS, system back on Android).

### CF-1103 Adaptive layouts for tablet, desktop and web

**As a** Supervisor, **I want** the same app to use the extra space on tablets and desktops, **so that** dashboards and tables are readable on big screens.

*Priority:* Must · *Status:* To do

- Given a width over 840 px, then navigation becomes a side rail and lists show detail panes side by side.
- Widget tests cover phone, tablet and desktop breakpoints.

### CF-1104 Find line stations on the local network

**As an** Inspector, **I want** the app to discover CeraFlaw stations on the Wi-Fi automatically, **so that** I don't type IP addresses.

*Priority:* Must · *Status:* To do

- Given a station advertises itself over mDNS, when I open Stations, then it appears with name, line and status within 5 seconds.
- I can still add a station by URL or by scanning a QR code shown on the station.

### CF-1105 Control a line station from my phone

**As an** Inspector, **I want** to start, monitor and finish line inspections from my phone, **so that** I can move around the line instead of standing at the PC.

*Priority:* Must · *Status:* To do

- Given I am connected to a station, when I start an inspection from the phone, then the desktop app and other phones show it as running.
- Only one inspection runs per station; a second start shows who started the current one.

### CF-1106 Smooth live view on mobile

**As an** Inspector, **I want** a smooth live feed on my phone, **so that** I can see defects as they cross the line.

*Priority:* Should · *Status:* To do

- Given good Wi-Fi, then the live view shows at least 10 fps using the MJPEG or WebRTC stream instead of polling.
- On a weak connection the app lowers quality instead of freezing and shows a connection indicator.

### CF-1107 Work offline and sync later

**As a** Field inspector, **I want** to keep working when there is no signal, **so that** inspections in warehouses and yards are never lost.

*Priority:* Must · *Status:* To do

- Given no network, when I complete an inspection, then it is saved on the device and marked Pending sync.
- When the network returns, pending items upload automatically and the badge clears; conflicts are shown, not overwritten.

### CF-1108 Keep the screen awake during inspections

**As an** Inspector, **I want** the screen to stay on while an inspection runs, **so that** I don't have to unlock the phone to check counts.

*Priority:* Should · *Status:* To do

- Given an inspection is running on screen, then the device does not sleep; when I leave the screen, normal sleep resumes.

### CF-1109 Dark, light and high-contrast themes on mobile

**As an** Inspector, **I want** a high-contrast theme for bright factory floors, **so that** I can read the screen in glare.

*Priority:* Could · *Status:* To do

- Given I choose High contrast in Settings, then all screens meet WCAG AAA contrast for text.

### CF-1110 Haptic and sound feedback

**As an** Inspector, **I want** a vibration or sound when a defect is counted or an action completes, **so that** I notice events without looking.

*Priority:* Could · *Status:* To do

- Given haptics are on, when a defect is counted, then the phone gives a short vibration; this can be turned off.

## Epic 12: On-device inspection with the phone camera

Let a phone inspect tiles by itself, offline, for spot checks, warehouse and returns.

### CF-1201 Run the defect model on the phone

**As a** Field inspector, **I want** the app to detect defects with my phone camera without a server, **so that** I can inspect anywhere.

*Priority:* Must · *Status:* To do

- Given the model is installed, when I point the camera at a tile, then boxes appear in real time at 15 fps or more on a mid-range 2024 phone.
- The model is exported to Core ML (iOS) and LiteRT/TFLite (Android) from the same weights as the station model.

### CF-1202 Inspect a single tile with a photo

**As a** Field inspector, **I want** to take one photo of a tile and get a verdict, **so that** spot checks are fast and repeatable.

*Priority:* Must · *Status:* To do

- When I capture a photo, then the app shows detected defects, a pass/fail verdict and lets me save it to a batch.
- A framing guide helps me fill the frame with one tile.

### CF-1203 Scan a batch tile by tile

**As a** Field inspector, **I want** to scan tiles one after another in a batch session, **so that** I can inspect a pallet sample and get a defect rate.

*Priority:* Must · *Status:* To do

- Given a batch session, each captured tile is numbered and the running defect rate is shown.
- When I finish, the batch is saved with all tile images and verdicts.

### CF-1204 Import photos from the gallery

**As a** Supervisor, **I want** to run detection on photos I already have, **so that** I can check images sent by customers or colleagues.

*Priority:* Should · *Status:* To do

- When I pick images from the gallery, then each is analysed and can be saved to a batch or a complaint.

### CF-1205 Torch and capture guidance

**As a** Field inspector, **I want** the app to warn me about blur, glare and low light, **so that** photos are good enough for reliable detection.

*Priority:* Should · *Status:* To do

- Given the image is blurred or too dark, then capture is blocked with a hint (hold steady, turn on torch, change angle).

### CF-1206 Measure defect size

**As a** Supervisor, **I want** defect sizes in millimetres, **so that** I can judge severity against our quality standard.

*Priority:* Could · *Status:* To do

- Given the tile size is known, then each defect shows approximate length and area in mm, with the estimation method explained.

### CF-1207 Manual correction on the phone

**As a** Field inspector, **I want** to add a missed defect or delete a false one, **so that** the record is correct and the model can learn from it.

*Priority:* Must · *Status:* To do

- When I draw a box and choose a class, then it is saved as a human label; deleted detections are kept as rejected for training.

### CF-1208 Choose model quality vs speed

**As a** Field inspector, **I want** to choose a fast or an accurate model, **so that** older phones still work.

*Priority:* Could · *Status:* To do

- Given several on-device models, then Settings shows each with size and expected speed, and the app suggests one for my device.

### CF-1209 Barcode or QR batch lookup

**As a** Field inspector, **I want** to scan the batch label on a pallet, **so that** the inspection is linked to the right batch without typing.

*Priority:* Should · *Status:* To do

- When I scan a barcode or QR code, then the batch ID is filled and matching batch details (if known) are shown.

## Epic 13: Accounts, roles and cloud sync

Give every user an identity and keep data safe and in sync across devices and sites.

### CF-1301 Sign in

**As an** Inspector, **I want** to sign in with my work email or company SSO, **so that** my inspections are attributed to me.

*Priority:* Must · *Status:* To do

- Given valid credentials, then I am signed in and stay signed in for 30 days unless an admin revokes it.
- Password reset by email works; SSO via Google Workspace or Microsoft Entra is supported.

### CF-1302 Roles and permissions

**As an** Admin, **I want** to give people roles (Inspector, Supervisor, Manager, ML engineer, Admin), **so that** people only see and do what they should.

*Priority:* Must · *Status:* To do

- Given an Inspector role, then the user can run inspections and see their site's history but cannot delete history or change settings.
- Permissions are enforced by the server, not only hidden in the UI.

### CF-1303 Organisation, plants and lines

**As an** Admin, **I want** to set up my company, plants, lines and stations, **so that** data is organised the way the factory is.

*Priority:* Must · *Status:* To do

- When I create a plant and lines, then stations and inspections are assigned to them and filters use them everywhere.

### CF-1304 Invite and manage users

**As an** Admin, **I want** to invite users by email and deactivate leavers, **so that** access stays under control.

*Priority:* Must · *Status:* To do

- When I invite someone, then they get an email link that creates their account with the chosen role.
- Deactivated users can no longer sign in, but their past records remain.

### CF-1305 Cloud sync of inspections

**As a** Supervisor, **I want** inspections from every station and phone to appear in one place, **so that** I see the whole plant without visiting each PC.

*Priority:* Must · *Status:* To do

- Given a station or phone is online, then completed inspections appear in the cloud within 1 minute.
- Each record keeps its origin device, station and user.

### CF-1306 Cloud storage for defect images

**As a** Supervisor, **I want** defect images stored with inspections, **so that** I can review evidence later from any device.

*Priority:* Should · *Status:* To do

- Given images are captured, then they upload in the background over Wi-Fi by default, with a setting to allow mobile data.

### CF-1307 On-premise deployment option

**As a** Plant manager, **I want** to run the CeraFlaw server inside our network, **so that** production data never leaves the plant.

*Priority:* Should · *Status:* To do

- Given the Docker Compose bundle, then the full server (API, database, storage) runs on a local machine with the same features as the cloud.

### CF-1308 Sign in to a station with my phone

**As an** Inspector, **I want** to unlock a station by scanning a code with my signed-in phone, **so that** shared PCs don't need passwords typed on them.

*Priority:* Could · *Status:* To do

- When I scan the station's QR code, then the station shows me as the operator for the next inspection.

### CF-1309 Profile and preferences

**As an** Inspector, **I want** to set my name, language, theme and notification preferences once, **so that** they follow me to any device.

*Priority:* Could · *Status:* To do

- When I change a preference on one device, then it applies on my other devices after sync.

## Epic 14: Dataset collection and labelling

Build a large, well-labelled, versioned dataset that keeps growing from real use.

### CF-1401 Dataset card for the current data

**As a** ML engineer, **I want** a documented record of the existing training data, **so that** we know what the current models learned from.

*Priority:* Must · *Status:* To do

- Then `docs/ml/dataset-card.md` lists source, licence, image count, instances per class, resolution and splits for each existing model.

### CF-1402 Defect taxonomy and labelling guide

**As a** ML engineer, **I want** an agreed list of defect classes with definitions and examples, **so that** everyone labels the same way.

*Priority:* Must · *Status:* Partial

- Then a labelling guide shows each class with a definition, 3+ positive and negative examples, box rules and a severity scale.
- QC staff sign off the taxonomy before relabelling starts.

### CF-1403 Capture training images from stations

**As a** ML engineer, **I want** stations to save sampled frames for training, **so that** the dataset matches real line conditions.

*Priority:* Must · *Status:* To do

- Given capture mode is on, then the station saves 1 in N frames plus every frame with a low-confidence detection, tagged with station, tile size and time.

### CF-1404 Flag misses and false alarms from the app

**As an** Inspector, **I want** to tap Report wrong result on a detection or a tile, **so that** the model gets better at our tiles.

*Priority:* Must · *Status:* To do

- When I report a result, then the image and my correction go to the labelling queue with my note.
- I see a count of reports that were used in training.

### CF-1405 Labelling tool integration

**As an** Annotator, **I want** images in the queue to open in our labelling tool (Label Studio or CVAT), **so that** labelling is fast and consistent.

*Priority:* Must · *Status:* To do

- Then new queue items sync to the labelling project, and finished labels sync back in YOLO format with the reviewer recorded.

### CF-1406 Review and agreement checks

**As a** ML engineer, **I want** a second person to review a sample of labels, **so that** label quality is measured.

*Priority:* Should · *Status:* To do

- Given 10% of labels are double-labelled, then a report shows agreement per class and flags annotators below the threshold.

### CF-1407 Versioned datasets

**As a** ML engineer, **I want** every dataset snapshot to have a version, **so that** any model can be traced to exactly the data it used.

*Priority:* Must · *Status:* To do

- Then each training run records the dataset version (for example with DVC), and a dataset can be restored by version.

### CF-1408 Frozen test set

**As a** ML engineer, **I want** a test set that is never used for training, **so that** model comparisons are fair.

*Priority:* Must · *Status:* Partial

- Then the test set is stored separately, covers every tile family and class, and the training pipeline refuses to train on it.

### CF-1409 Defect-free negatives

**As a** ML engineer, **I want** plenty of clean tile images in the dataset, **so that** false alarms on patterned glazes drop.

*Priority:* Should · *Status:* To do

- Then at least 30% of training images contain no defects, across all tile designs in production.

### CF-1410 Active learning queue

**As a** ML engineer, **I want** the most useful unlabelled images to be labelled first, **so that** labelling time has the biggest effect.

*Priority:* Should · *Status:* To do

- Then the queue is sorted by model uncertainty and class rarity, and shows expected impact per batch of labels.

### CF-1411 Augmentation and synthetic defects

**As a** ML engineer, **I want** augmentations and synthetic defects for rare classes, **so that** rare defects are detected reliably.

*Priority:* Could · *Status:* Partial

- Then the training config includes lighting, blur, glare and copy-paste augmentation, and rare classes reach at least 500 instances including synthetic ones, reported separately.

### CF-1412 Privacy filter for captured images

**As a** Plant manager, **I want** faces and people blurred in captured training images, **so that** we respect staff privacy.

*Priority:* Should · *Status:* To do

- Given a person is detected in a captured frame, then the region is blurred before storage, or the frame is discarded.

### CF-1413 Import open tile defect datasets

**As a** ML engineer, **I want** to pull public tile defect datasets from Roboflow Universe, Kaggle, Mendeley and GitHub into one labelled dataset, **so that** we can train more defect types without labelling everything ourselves.

*Priority:* Should · *Status:* To do

- Given the verified sources in `docs/ml/open-datasets.md`, when `scripts/open_datasets.py fetch` runs with `ROBOFLOW_API_KEY` set and a Kaggle token in `~/.kaggle`, then each source is downloaded into `data/open/<source>/<version>/` and nothing else is written.
- When `scripts/open_datasets.py merge` runs, then classes are remapped to taxonomy v2 by the mapping table, duplicate images (same hash) are dropped, and one YOLO and one COCO dataset are written with a manifest listing source, version, licence and attribution for every image.
- Given a source whose licence is not marked Verified with commercial use allowed, then `merge` refuses it unless `--research` is passed, and research merges are written to a separate folder that the training notebook will not ship from.
- Given a missing API key or token, then the script exits with a message naming the variable or file to set, and never prints the key.

### CF-1414 Extended defect taxonomy (v2)

**As a** ML engineer, **I want** eight defect classes (edge chipping, broken corner, line/crack, scratch, pinhole, stain, glaze defect, other surface defect), **so that** operators see what kind of flaw each tile has.

*Priority:* Should · *Status:* To do

- Then the CF-1402 labelling guide defines all eight classes with 3+ positive and negative examples each, and QC signs it off.
- Then `backend/models/classes.txt` for v2 weights lists the eight labels in class-ID order, and no label is a substring of another.
- Given current data labelled `edge-chipping/broken-corner`, then those boxes are reviewed and relabelled as `edge-chipping` or `broken-corner`.
- Then `dataset_tools.py balance` reports each v2 class, and stain, scratch and broken corner reach the per-class targets in the dataset plan before v2 weights are trained for release.

## Epic 15: Model training, evaluation and MLOps

Train, compare, approve and ship models safely and repeatably.

### CF-1501 Reproducible training pipeline

**As a** ML engineer, **I want** a script or workflow that trains a model from a dataset version, **so that** anyone can reproduce a model.

*Priority:* Must · *Status:* To do

- Given a dataset version and config, when I run the pipeline, then it trains, evaluates and saves weights, metrics and the config used.

### CF-1502 Evaluate against the frozen test set

**As a** ML engineer, **I want** every model evaluated on the same test set with per-class metrics, **so that** I know if a model is actually better.

*Priority:* Must · *Status:* Partial

- Then the evaluation report shows precision, recall, mAP50, mAP50-95 per class, confusion matrix and example failures.

### CF-1503 Per-tile recall on recorded line video

**As a** ML engineer, **I want** models tested on recorded line video with known defect counts, **so that** we measure what operators care about.

*Priority:* Must · *Status:* To do

- Given labelled reference videos, then the pipeline reports per-tile recall, false alarms per 100 tiles, and count error per batch.

### CF-1504 Try current YOLO families

**As a** ML engineer, **I want** to benchmark YOLO11 and YOLO26 against our YOLOv8 models, **so that** we use the best accuracy for our speed budget.

*Priority:* Should · *Status:* To do

- Then a benchmark table compares accuracy and speed on desktop CPU, GPU and phones for each family and size.

### CF-1505 Model registry

**As a** ML engineer, **I want** a registry of model versions with metrics and status, **so that** we always know which model runs where.

*Priority:* Must · *Status:* To do

- Then each model has a version, dataset version, metrics, model card and status (candidate, approved, retired), and stations report which version they run.

### CF-1506 Approval gate before release

**As a** Plant manager, **I want** new models to need approval before they reach the line, **so that** quality doesn't drop by accident.

*Priority:* Must · *Status:* To do

- Given a candidate is worse than the current model on any main class by more than 2 points, then it cannot be approved without a written override.

### CF-1507 Over-the-air model updates

**As a** Maintainer, **I want** approved models to roll out to stations and phones automatically, **so that** no one copies files by hand.

*Priority:* Should · *Status:* To do

- When a model is approved for a line, then its stations download it, verify the checksum and switch at the next inspection start.
- Rollback to the previous model is one click.

### CF-1508 Export for mobile

**As a** ML engineer, **I want** each approved model exported to Core ML and LiteRT automatically, **so that** phones always run the same model version as stations.

*Priority:* Must · *Status:* To do

- Then the pipeline exports, runs a parity check (mAP difference < 1 point) and publishes the mobile files with the release.

### CF-1509 Shadow and A/B testing

**As a** ML engineer, **I want** to run a candidate model in shadow mode on a station, **so that** I see how it performs on live data without affecting counts.

*Priority:* Could · *Status:* To do

- Given shadow mode, then both models run, only the approved one affects counts, and a comparison report is produced.

### CF-1510 Drift monitoring

**As a** ML engineer, **I want** alerts when live data looks different from training data, **so that** we retrain before accuracy drops.

*Priority:* Could · *Status:* To do

- Then the system tracks confidence distributions and image statistics per station and alerts when they shift beyond a threshold.

### CF-1511 RF-DETR detector support

**As a** ML engineer, **I want** the backend to run RF-DETR weights as well as YOLO, **so that** we can use Apache 2.0 models with better accuracy (ADR 0012).

*Priority:* Should · *Status:* To do

- Given `CERAFLAW_MODEL_PATH` points to RF-DETR weights (Nano, Small or Medium), when a spot-check or line run starts, then detections come back in the same box format as YOLO and verdicts, counts and annotated images work unchanged.
- Given RF-DETR is not installed, when such weights are selected, then the API returns a clear error naming the missing package and the server keeps running.
- Then `scripts/benchmark_models.py` reports RF-DETR and YOLO weights side by side (mAP50, per-tile recall, CPU ms per frame) on the same frozen split.
- Tests use a fake RF-DETR predictor and never load real weights.

### CF-1512 Cloud and local training notebooks

**As a** ML engineer, **I want** a training notebook for Google Colab and Kaggle and a matching script for this Mac, **so that** I can train RF-DETR on a GPU without a dedicated server.

*Priority:* Should · *Status:* To do

- Given the merged dataset from CF-1413, when the notebook runs on a Colab or Kaggle GPU, then it trains RF-DETR Small, saves `best` weights, the class list, the training config and validation metrics as one downloadable bundle.
- Given an Apple Silicon Mac, when `scripts/train_rfdetr.py --device mps` runs, then the same training works locally with smaller batch sizes.
- Then every run records dataset version, seed and package versions so results can be reproduced (CF-1501).
- Then the bundle is only copied into `backend/models/` after it passes the ADR 0011 gate, and `docs/ml/model-card.md` is updated with the measured metrics.

## Epic 16: Detection quality and tile-level results

Turn raw detections into reliable per-tile verdicts and measurements.

### CF-1601 Detect and count tiles

**As a** Supervisor, **I want** the system to count tiles passing the camera, **so that** I know how many were inspected.

*Priority:* Must · *Status:* To do

- Then each tile gets an ID as it crosses the line, and the inspection shows tiles inspected live and in history.

### CF-1602 Per-tile pass/fail verdict

**As a** Supervisor, **I want** every tile marked pass or fail, **so that** I get a defect rate per batch, not just defect counts.

*Priority:* Must · *Status:* To do

- Given a tile has any defect, then its per-tile verdict is computed by `verdict.py` using the ADR 0010 / CF-2501 rules (same thresholds, box merge and crack rule as spot-checks); the batch shows defect rate as failed/inspected.
- The batch rule is FAIL at `CERAFLAW_RUN_FAIL_DEFECTS` only until this story lands.

### CF-1603 Tile grading

**As a** Plant manager, **I want** tiles graded (for example Premium, Standard, Reject) by rules, **so that** results match how we sort and sell tiles.

*Priority:* Should · *Status:* To do

- Given grading rules per product (defect types, counts, sizes), then each tile gets a grade and the batch shows the grade mix.

### CF-1604 Stronger tracker

**As a** ML engineer, **I want** ByteTrack or BoT-SORT instead of the centroid tracker, **so that** fast conveyors don't cause double counts or misses.

*Priority:* Must · *Status:* To do

- Then double counts on the reference videos drop by at least 50% versus the centroid tracker, verified by a test.

### CF-1605 Guided station calibration

**As a** Maintainer, **I want** a setup wizard for camera position, counting line and scale, **so that** every station is configured correctly.

*Priority:* Should · *Status:* To do

- When I run calibration, then the wizard checks focus, exposure and tile fill, lets me drag the counting line, and measures pixels-per-mm with a reference tile.

### CF-1606 Per-product confidence thresholds

**As a** ML engineer, **I want** confidence thresholds per class and per product, **so that** patterned tiles don't flood us with false alarms.

*Priority:* Should · *Status:* To do

- Then thresholds can be set per class and product, and the active values are stored with each inspection.

### CF-1607 Motion gating

**As a** Maintainer, **I want** inference to pause when the conveyor stops, **so that** CPU and power use drop when the line is idle.

*Priority:* Should · *Status:* To do

- Given no motion for 2 seconds, then inference pauses and resumes within one frame of motion (uses the existing `detect_motion`).

### CF-1608 GPU and accelerator support

**As a** Maintainer, **I want** the station to use an NVIDIA GPU, Apple Neural Engine or Intel NPU when present, **so that** larger, more accurate models run in real time.

*Priority:* Could · *Status:* To do

- Then the backend picks the best available device and reports it in `/api/health`; a setting can force CPU.

### CF-1609 Multiple cameras per tile

**As a** Plant manager, **I want** two or more cameras (for example top and edge views) to inspect each tile, **so that** edge chips on all sides are caught.

*Priority:* Could · *Status:* To do

- Given cameras are synchronised by tile ID, then defects from all views are merged into one tile verdict.

### CF-1610 Higher-resolution station feed for hairline cracks

**As a** ML engineer, **I want** the station to give the model more pixels per tile than the 1024x768 resize allows, **so that** hairline cracks are no longer thinner than a pixel.

*Priority:* Should · *Status:* To do

- Given a model trained at 1024 px beats the 640 px model on line/crack per-tile recall on the frozen test split (`evaluate_per_tile.py --imgsz 1024 --frame-size` with the new feed), then the station camera is at least 5 MP and the backend's inference frame size is configurable instead of fixed at 1024x768.
- Counting-line coordinates keep working when the frame size changes.
- If 1024 px does not beat 640 px, this story is closed with the comparison attached.

### CF-1611 Show any number of defect types

**As an** Inspector, **I want** the app to show every defect type the model reports, **so that** new types such as stains and scratches appear without an app update.

*Priority:* Should · *Status:* To do

- Given the backend reports `defect_counts` with classes the app has no style for, then the app still lists them with their label, a neutral colour and a generic marker shape.
- Then each known v2 class has its own marker shape and label, so classes never rely on colour alone (design system rule), at 390x844 and 1400x1000.
- Given a pre-2.0 backend that sends only the three legacy count fields, then the app shows those three as today.
- Then History, CSV export, live counts, spot-check results and the dashboard Pareto all list the same classes in the same order.

## Epic 17: UI and UX redesign

A modern, consistent, factory-friendly interface that is easy to learn.

### CF-1701 Design system

**As an** Inspector, **I want** a consistent look across every screen and platform, **so that** the app feels professional and predictable.

*Priority:* Must · *Status:* To do

- Then a documented design system defines colours, type scale, spacing, components and icons, implemented as a Flutter theme and component library.

### CF-1702 Home dashboard

**As a** Supervisor, **I want** a home screen with today's inspections, defect rate and alerts, **so that** I see what matters as soon as I open the app.

*Priority:* Must · *Status:* To do

- Then Home shows today's tiles inspected, defect rate, top defect type, running inspections and unread alerts, each tappable.

### CF-1703 Glanceable live inspection screen

**As an** Inspector, **I want** big, clear numbers and a colour status on the live screen, **so that** I can read it from a few metres away.

*Priority:* Must · *Status:* To do

- Then defect rate and last verdict use at least 48 pt text, status colour changes at thresholds, and the layout works in portrait and landscape.

### CF-1704 Tap a defect to inspect it

**As an** Inspector, **I want** to tap a counted defect and see its crop, class and confidence, **so that** I can check whether it's real.

*Priority:* Should · *Status:* To do

- When I tap a defect in the live list or image, then a detail sheet shows the crop, class, confidence, time and Report wrong result.

### CF-1705 Colour-blind-safe defect colours

**As an** Inspector, **I want** defect classes shown with colours and shapes that work for colour-blind users, **so that** everyone can tell them apart.

*Priority:* Should · *Status:* To do

- Then class colours pass a deuteranopia/protanopia simulation and each class also has a distinct icon or label.

### CF-1706 Large touch targets for gloves

**As an** Inspector, **I want** buttons big enough to use with work gloves, **so that** I don't take gloves off.

*Priority:* Should · *Status:* To do

- Then primary actions are at least 56x56 dp and destructive actions require a deliberate confirm.

### CF-1707 Onboarding tour

**As an** Inspector, **I want** a short first-run tour, **so that** I can start my first inspection without training.

*Priority:* Should · *Status:* To do

- Given a first launch, then a 4-step skippable tour explains Inspect, History, Alerts and Help, and can be replayed from More.

### CF-1708 Accessibility

**As an** Inspector, **I want** screen reader labels and dynamic text sizes, **so that** the app works for people with visual impairments.

*Priority:* Should · *Status:* To do

- Then all controls have semantic labels, text scales to 200% without clipping, and automated accessibility checks run in widget tests.

### CF-1709 Empty, loading and error states

**As an** Inspector, **I want** clear messages when there's nothing yet, something is loading, or it failed, **so that** I always know what's happening.

*Priority:* Must · *Status:* To do

- Then every list and screen has designed empty, loading (skeleton) and error states with a retry action.

### CF-1710 Search everywhere

**As a** Supervisor, **I want** one search box for batches, stations, notes and users, **so that** I find things fast.

*Priority:* Could · *Status:* To do

- When I type at least 2 characters, then results are grouped by type and open the matching item.

### CF-1711 App branding refresh

**As a** Plant manager, **I want** a refreshed logo, icon and splash screen, **so that** the product looks finished in app stores.

*Priority:* Could · *Status:* Done (logo, in-app mark, platform icons and splash screens all come from `frontend/tool/brand/generate_icons.py`; desktop uses the in-app `LaunchScreen`)

- Then app icons and splash screens exist for every platform at all required sizes, generated from one source.

## Epic 18: Reporting and analytics

Turn inspection data into decisions.

### CF-1801 Defect trend charts

**As a** Supervisor, **I want** charts of defect rate and counts over time, **so that** I can see if quality is improving.

*Priority:* Must · *Status:* To do

- Then I can view defect rate per day, week or month, filtered by plant, line, product and defect type.

### CF-1802 Defect Pareto

**As a** Plant manager, **I want** a Pareto chart of defect types, **so that** we fix the biggest problems first.

*Priority:* Should · *Status:* To do

- Then the chart ranks defect types by count with cumulative percentage for the selected period.

### CF-1803 Shift report

**As a** Supervisor, **I want** an automatic report at the end of each shift, **so that** handover is quick and consistent.

*Priority:* Should · *Status:* To do

- Given shift times are configured, then a report with inspections, defect rate, top defects and notes is generated at shift end.

### CF-1804 Batch report PDF

**As a** Supervisor, **I want** a PDF report for a batch with images, **so that** I can send quality evidence to customers.

*Priority:* Must · *Status:* To do

- When I export a batch, then the PDF has batch details, tile counts, defect rate, grade mix, defect images and the model version.

### CF-1805 CSV and Excel export

**As a** Supervisor, **I want** to export any filtered list to CSV or Excel, **so that** I can analyse data in my own tools.

*Priority:* Must · *Status:* To do

- When I export, then the file contains the visible rows and all fields, with UTC and local timestamps.

### CF-1806 Scheduled email reports

**As a** Plant manager, **I want** daily or weekly reports emailed to me, **so that** I stay informed without opening the app.

*Priority:* Could · *Status:* To do

- Given a schedule and recipients, then the report is emailed as PDF with a link to the dashboard.

### CF-1807 Compare lines and products

**As a** Plant manager, **I want** to compare defect rates between lines, products and shifts, **so that** I can find where problems come from.

*Priority:* Should · *Status:* To do

- Then a comparison view shows side-by-side metrics with statistical significance indicated.

### CF-1808 Correlate with production parameters

**As a** Plant manager, **I want** defect rates shown against kiln temperature, glaze batch and press data, **so that** we find root causes.

*Priority:* Could · *Status:* To do

- Given production parameters are imported, then charts can overlay them on defect rate for the same time range.

### CF-1809 Web dashboard

**As a** Plant manager, **I want** a browser dashboard, **so that** I can check quality from my office PC without installing anything.

*Priority:* Should · *Status:* To do

- Then the Flutter web build offers dashboards, history and reports with the same sign-in and permissions.

## Epic 19: Alerts and notifications

Tell the right people about problems in time to act.

### CF-1901 Push notifications

**As a** Supervisor, **I want** push notifications on my phone, **so that** I hear about problems wherever I am.

*Priority:* Must · *Status:* To do

- Given an alert rule fires, then subscribed users get a push notification within 10 seconds that opens the related inspection.

### CF-1902 Defect rate threshold alerts

**As a** Supervisor, **I want** an alert when defect rate passes a limit over a rolling window, **so that** we stop a bad run early.

*Priority:* Must · *Status:* To do

- Given a rule like defect rate > 5% over 100 tiles, when it is exceeded, then an alert fires once and resets when the rate recovers.

### CF-1903 Defect type spike alerts

**As a** Supervisor, **I want** an alert when one defect type suddenly increases, **so that** I catch specific machine problems.

*Priority:* Should · *Status:* To do

- Given a baseline per type, when a type exceeds 3x its baseline in an hour, then an alert names the type and line.

### CF-1904 Station health alerts

**As a** Maintainer, **I want** alerts when a station goes offline, the camera fails or frames stop, **so that** downtime is short.

*Priority:* Must · *Status:* To do

- Given a station misses heartbeats for 60 seconds or reports a camera error, then maintainers are alerted.

### CF-1905 Alert inbox and acknowledgement

**As a** Supervisor, **I want** an Alerts tab where I acknowledge and comment on alerts, **so that** the team knows who is handling what.

*Priority:* Should · *Status:* To do

- When I acknowledge an alert, then others see who acknowledged it and when; unacknowledged alerts escalate after a set time.

### CF-1906 Quiet hours and preferences

**As a** Supervisor, **I want** to choose which alerts I get and when, **so that** I'm not woken for minor issues.

*Priority:* Could · *Status:* To do

- Then I can mute alert types, set quiet hours and choose push, email or both per type.

### CF-1907 Line stack-light output

**As a** Plant manager, **I want** the station to drive a stack light or buzzer on alerts, **so that** people on the floor notice immediately.

*Priority:* Could · *Status:* To do

- Given a USB or network relay is configured, then alert severity maps to light colours and an optional buzzer.

## Epic 20: Integrations

Fit CeraFlaw into the factory's existing systems.

### CF-2001 Reject signal to the line

**As a** Plant manager, **I want** the station to send a reject signal for failed tiles, **so that** bad tiles are removed automatically.

*Priority:* Should · *Status:* To do

- Given a PLC connection (Modbus TCP or OPC UA), when a tile fails, then a reject signal is sent with the tile's timing offset; signals are logged.

### CF-2002 Import batches from MES/ERP

**As a** Supervisor, **I want** batch IDs and product details to come from our MES, **so that** operators pick batches instead of typing them.

*Priority:* Should · *Status:* To do

- Given an MES connection or CSV import, then Start shows the scheduled batches for the line with product and tile size filled in.

### CF-2003 Webhooks

**As a** Maintainer, **I want** webhooks for inspection finished, alert fired and model changed, **so that** other systems react to CeraFlaw events.

*Priority:* Should · *Status:* To do

- When an event happens, then a signed JSON payload is POSTed to each configured URL, with retries and a delivery log.

### CF-2004 Versioned public API

**As a** Maintainer, **I want** a documented, versioned API with API keys, **so that** we can build our own tools on CeraFlaw.

*Priority:* Must · *Status:* To do

- Then `/api/v2` is documented in OpenAPI, requires an API key or token, and v1 keeps working until 3.0.

### CF-2005 Spreadsheet and BI connectors

**As a** Plant manager, **I want** to pull CeraFlaw data into Power BI or Google Sheets, **so that** it fits our existing reporting.

*Priority:* Could · *Status:* To do

- Then a read-only reporting endpoint or scheduled export supports Power BI and Google Sheets refresh.

### CF-2006 Customer quality portal links

**As a** Supervisor, **I want** to share a read-only batch report link with a customer, **so that** customers can verify quality themselves.

*Priority:* Could · *Status:* To do

- When I share a batch, then a link that expires after a set time shows the batch report without sign-in.

## Epic 21: Multi-line operations and fleet management

Run many stations across lines and plants with little effort.

### CF-2101 Station registry and status

**As a** Maintainer, **I want** a list of all stations with status, model version and last seen, **so that** I know the health of the fleet at a glance.

*Priority:* Must · *Status:* To do

- Then each station shows online/offline, current inspection, model version, app version, CPU/GPU load and last heartbeat.

### CF-2102 Remote station configuration

**As a** Maintainer, **I want** to change a station's camera, thresholds and counting line remotely, **so that** I don't walk to every PC.

*Priority:* Should · *Status:* To do

- When I save a configuration change, then the station applies it before its next inspection and records who changed what.

### CF-2103 Multiple cameras per backend

**As a** Maintainer, **I want** one backend PC to serve several cameras or lines, **so that** we need fewer PCs.

*Priority:* Should · *Status:* To do

- Given several camera sources are configured, then each runs its own worker and inspection independently under one API.

### CF-2104 Station software updates

**As a** Maintainer, **I want** station software to update itself from releases, **so that** all stations stay on supported versions.

*Priority:* Could · *Status:* To do

- Given an update is available, then the station downloads it, installs at an idle time and reports success or rolls back.

### CF-2105 Backend packaged as a service

**As a** Maintainer, **I want** installers that set up the backend as a system service, **so that** stations start automatically after power cuts.

*Priority:* Must · *Status:* To do

- Then Windows, macOS and Linux installers register the backend as a service with automatic restart (covers CF-1007 for desktop).

### CF-2106 Line and shift configuration

**As an** Admin, **I want** to define shifts and production calendars per plant, **so that** reports and alerts follow real shift times.

*Priority:* Should · *Status:* To do

- Then shifts have names, times and days, and inspections are tagged with the shift they ran in.

## Epic 22: Security, privacy and compliance

Protect data and meet the expectations of industrial customers.

### CF-2201 Encrypted connections

**As an** Admin, **I want** all traffic between apps, stations and server encrypted, **so that** data can't be read on the network.

*Priority:* Must · *Status:* To do

- Then cloud and on-prem servers use TLS; stations use TLS or a pinned self-signed certificate on the LAN.

### CF-2202 Audit log

**As an** Admin, **I want** a log of sign-ins, setting changes, deletions and model changes, **so that** we can investigate incidents and pass audits.

*Priority:* Must · *Status:* To do

- Then audit entries record who, what, when and from where, are read-only, and are kept for at least one year.

### CF-2203 Data retention policies

**As an** Admin, **I want** to set how long images and inspections are kept, **so that** storage and privacy rules are respected.

*Priority:* Should · *Status:* To do

- Given a retention period, then older images are deleted automatically while summary records are kept, and deletions are audited.

### CF-2204 Soft delete and restore

**As a** Supervisor, **I want** deleted inspections to go to a bin for 30 days, **so that** mistakes can be undone.

*Priority:* Should · *Status:* To do

- When I delete an inspection, then it moves to Deleted items and can be restored by a Supervisor for 30 days.

### CF-2205 Secure model files

**As a** Maintainer, **I want** model files signed and verified before loading, **so that** a tampered model can't run code on stations.

*Priority:* Should · *Status:* To do

- Then models are distributed with signatures, stations refuse unsigned models, and safer formats (ONNX, TorchScript) are preferred over pickles.

### CF-2206 Dependency and secret scanning

**As a** Maintainer, **I want** automatic scanning for vulnerable dependencies and leaked secrets, **so that** security problems are caught in CI.

*Priority:* Must · *Status:* Done (`security.yml`, part of the required **CI passed** check and run weekly; gate in `backend/scripts/security_gate.py`)

- Then CI runs dependency audit (pip-audit, `dart pub outdated`), CodeQL and secret scanning, and fails on high-severity findings.

### CF-2207 GDPR-ready data handling

**As an** Admin, **I want** to export and delete a user's personal data, **so that** we meet privacy law.

*Priority:* Could · *Status:* To do

- When an admin requests it, then a user's personal data is exported as JSON or erased, while inspection records are kept anonymised.

## Epic 23: Reliability, observability and performance

Keep the system fast, healthy and easy to diagnose.

### CF-2301 Structured logs and log viewer

**As a** Maintainer, **I want** structured logs from stations viewable in the app, **so that** I diagnose problems without remote desktop.

*Priority:* Should · *Status:* To do

- Then logs are JSON with correlation IDs and the station detail screen shows the last 1,000 lines with filters.

### CF-2302 Metrics endpoint

**As a** Maintainer, **I want** a Prometheus metrics endpoint on stations and server, **so that** we can monitor FPS, latency and errors.

*Priority:* Should · *Status:* To do

- Then `/metrics` exposes frames per second, inference latency, queue lengths, errors and uptime.

### CF-2303 Crash reporting

**As a** Maintainer, **I want** app crashes reported automatically, **so that** bugs get fixed before users report them.

*Priority:* Must · *Status:* To do

- Then mobile and desktop crashes are sent (with consent) to a crash service with app version and device details, without personal data.

### CF-2304 Resilient inspections

**As an** Inspector, **I want** an inspection to survive a backend restart, **so that** a crash doesn't lose a running batch.

*Priority:* Must · *Status:* To do

- Given the backend restarts mid-run, then on restart it marks the run as interrupted with counts so far saved, and the app offers to resume or finish it.

### CF-2305 Database migrations

**As a** Maintainer, **I want** safe automatic schema migrations, **so that** upgrades never break existing history.

*Priority:* Must · *Status:* To do

- Then schema changes are numbered migrations applied on start, with a test that upgrades a database from every released version.

### CF-2306 Performance budget in CI

**As a** ML engineer, **I want** CI to fail if inference or API latency regresses, **so that** the product stays real-time.

*Priority:* Could · *Status:* To do

- Then a benchmark job measures frames per second on a fixed clip and fails if it drops more than 10% from the baseline.

### CF-2307 End-to-end tests

**As a** Maintainer, **I want** automated tests that drive the real app against a real backend, **so that** releases don't break the main flow.

*Priority:* Should · *Status:* To do

- Then an integration test runs the backend on the sample video and the app via `integration_test`, covering start, live counts, finish and history, on every release.

### CF-2308 Backup and restore

**As an** Admin, **I want** automatic backups of the server database and images, **so that** we can recover from disk failure.

*Priority:* Must · *Status:* Done (nightly zip backups with catch-up, 30-day retention, `/api/backups` list, create, download and verify, offline CLI restore, ADR 0013, procedure in `docs/operations/deployment.md`; app **More > Backups** shows the schedule and last error, backs up now and verifies. The restore test at each release is a release-checklist step.)

- Then nightly backups run with 30-day retention, and a documented restore is tested each release.

## Epic 24: Localisation, help and support

Make CeraFlaw usable by every operator and easy to get help with.

### CF-2401 Sinhala and Tamil translations

**As an** Inspector, **I want** the app in Sinhala or Tamil, **so that** operators who prefer their own language can use it confidently.

*Priority:* Must · *Status:* To do

- Then all UI text is externalised (ARB files), Sinhala and Tamil translations are complete, and the language can be changed in Settings.

### CF-2402 More languages

**As a** Plant manager, **I want** support for additional languages, **so that** plants in other countries can use it.

*Priority:* Could · *Status:* To do

- Then adding a language requires only a new ARB file, and right-to-left layouts work.

### CF-2403 Local units and formats

**As a** Supervisor, **I want** dates, numbers and sizes in my local format, **so that** reports read naturally.

*Priority:* Should · *Status:* To do

- Then dates, times, decimals and units (cm, mm, inches) follow the chosen locale.

### CF-2404 Searchable in-app help

**As an** Inspector, **I want** a searchable help centre in the app, **so that** I can solve common problems myself.

*Priority:* Should · *Status:* To do

- Then the manual is split into searchable articles with images, available offline, in every supported language.

### CF-2405 Contextual help

**As an** Inspector, **I want** a help icon on each screen that explains it, **so that** I learn as I go.

*Priority:* Could · *Status:* To do

- When I tap help on a screen, then the matching help article opens at the right section.

### CF-2406 Send feedback and support requests

**As an** Inspector, **I want** to send feedback or a support request with logs from the app, **so that** problems get fixed quickly.

*Priority:* Should · *Status:* To do

- When I send feedback, then it includes my message, optional screenshot, app version and recent logs (with consent).

### CF-2407 Release notes in the app

**As an** Inspector, **I want** to see what's new after an update, **so that** I know about new features and fixes.

*Priority:* Could · *Status:* To do

- Given the app was updated, then a What's new sheet shows the release notes once.

### CF-2408 Training mode

**As a** Supervisor, **I want** a training mode that uses recorded video and doesn't save to history, **so that** new staff can practise safely.

*Priority:* Should · *Status:* To do

- Given training mode is on, then inspections run on sample footage, are clearly labelled TRAINING, and are not synced or counted in reports.

## Epic 25: Verdict integrity and traceability

Make every PASS / REVIEW / FAIL trustworthy and traceable to a batch, shift, operator and model. This is the MVP+ release; the scope, edge cases and decisions are in [MVP+ scope](mvp-plus-scope.md) and [ADR 0010](../architecture/adr/0010-verdict-rules.md).

### CF-2501 One verdict engine with stored provenance

**As a** Supervisor, **I want** every PASS / REVIEW / FAIL to come from the same documented rules and to record how it was reached, **so that** results are consistent and defensible.

*Priority:* Must · *Status:* Done (`verdict.py`, ADR 0010, runtime thresholds; open edge cases V16, V19, V20 covered in CF-2502/CF-2504)

- Given a spot-check or line run, then the verdict is computed by one `verdict.py` module following ADR 0010.
- Thresholds come from `CERAFLAW_CONFIDENCE` (0.25), `CERAFLAW_REVIEW_CONF` (0.40) and `CERAFLAW_FAIL_CONF` (0.60); severity labels use the same values.
- A crack from 0.25 to below 0.60 is REVIEW, at 0.60 or more is FAIL, unless `CERAFLAW_CRACK_ALWAYS_FAILS=true`.
- Boxes with IoU > 0.5 are merged; non-crack detections below 0.40 do not affect the verdict.
- Line runs are FAIL at `CERAFLAW_RUN_FAIL_DEFECTS` (default 5) counted defects or one crack >= 0.60, REVIEW for 1 to 4, PASS for 0.
- Each record stores `ai_verdict`, `rule_version`, thresholds, `model_name` and `model_sha256`; pytest covers every rules-table row and the exact boundary values.

### CF-2502 Never report PASS for a run or photo that was not inspected

**As a** Supervisor, **I want** crashed runs and unusable photos kept out of the pass rate, **so that** a PASS always means a tile was checked.

*Priority:* Must · *Status:* Done (backend quality gate, RETAKE, zero-frame run, model-load failure, HEIC/EXIF; app RETAKE card and operator fields)

- Given a run starts, then it is stored with `status = running` and no verdict; on stop it becomes `completed` with a verdict.
- Given the backend restarts with a run still running, then it becomes `incomplete` with counts so far and the app shows INCOMPLETE.
- Given a photo fails the blur, exposure or one-tile check, then the API returns `RETAKE` with a reason and nothing is saved.
- The migration converts existing rows with no `ended_at` to `incomplete`.

### CF-2503 Resolve REVIEW results

**As a** Supervisor, **I want** to confirm a REVIEW as PASS or FAIL with a reason, **so that** borderline tiles get a final decision with a name on it.

*Priority:* Must · *Status:* Done (backend `POST /api/inspections/{id}/resolve`; app: History "Needs review" filter, resolve dialog with reason and name, dashboard verdict mix)

- When I resolve a REVIEW, then `final_verdict`, `resolved_by`, `resolved_at` and `reason` are saved and `ai_verdict` is unchanged.
- History has an Open reviews filter, and the Fail filter shows only FAIL.
- The dashboard shows PASS, open REVIEW, FAIL and INCOMPLETE separately; pass rate = PASS / (PASS + FAIL) on final verdicts.

### CF-2504 Normalised batch IDs and a batch view

**As a** Supervisor, **I want** one ID and one page per batch listing every run and spot-check, **so that** I can trace a batch from line to warehouse.

*Priority:* Must · *Status:* Done (backend: normalisation, pattern, batch view, merge, tile-size warning, date search; app: batch view from History and detail, **Merge into another batch** and per-record **Correct batch ID** with reason and name, `test/sprint1_close_test.dart`)

- Batch IDs are trimmed, upper-cased and space-collapsed before saving; optional `CERAFLAW_BATCH_PATTERN` rejects non-matching IDs with a message.
- `GET /api/batches/{id}` returns all records, counts by verdict and the batch disposition (worst final verdict, open REVIEWs shown).
- Starting a batch with a different tile size from its earlier records shows a warning.
- History search by batch ID and date range queries the whole database, with pagination.

### CF-2505 Operator, station and shift on every record

**As a** Supervisor, **I want** to know who, where and in which shift each result was produced, **so that** handoffs and audits do not rely on memory.

*Priority:* Must · *Status:* Done (backend: operator required, station, shift and timezone, `server_time` in `/api/health`; app: operator entry on Start, Spot-Check, Live Line and Settings, Dashboard clock-drift warning above 5 minutes (S14))

- The operator types their name at shift start; it is sent with every inspection until sign-in (CF-1301) replaces it.
- Stations have `CERAFLAW_STATION_NAME`; spot-checks record the device name.
- Shifts come from `CERAFLAW_SHIFTS` (default `A=06:00-14:00,B=14:00-22:00,C=22:00-06:00`) in `CERAFLAW_TIMEZONE`; overnight shifts belong to their start date; records are tagged at start time.

### CF-2506 Shift handoff summary

**As an** incoming Inspector, **I want** a summary of the last shift, **so that** I know what is running, unresolved and noted.

*Priority:* Must · *Status:* Done (backend: `GET /api/handoff`, notes, takeover, handoff saved at each shift end in `handoff_snapshots` with `GET /api/handoffs` (S7); app: Handoff screen from Dashboard with empty state, take over and **Saved at shift end** list)

- The Handoff screen shows the last shift's inspections by verdict, defects by type, any running run, open REVIEWs, INCOMPLETE runs and notes.
- Given a run is still running, then I can take it over (operator change recorded with time) or finish it.
- The summary is reachable from the dashboard on phone and desktop and is generated even if nobody opens it.

### CF-2507 Evidence and demo separation for spot-checks

**As a** Supervisor, **I want** the annotated image kept with each saved spot-check and demo results kept out of production data, **so that** I can show evidence and trust the KPIs.

*Priority:* Must · *Status:* Done (backend: JPEG evidence, demo flags and filters, HEIC/EXIF; app: evidence image and DEMO badge in History and detail, Show demo data toggle, **Mark as demo / Mark as production** in record detail (V23))

- A saved spot-check stores its annotated JPEG, served by `GET /api/inspections/{id}/image` and viewable from History.
- Sample tile, demo video and training runs are saved with `is_demo = true` and excluded from KPIs, batch views and exports unless Show demo data is on.
- Uploads accept JPEG, PNG and HEIC, apply EXIF orientation, and reject files over 20 MB with a message.

### CF-2508 Protect history from loss

**As a** Supervisor, **I want** deletions to be deliberate and reversible, **so that** the production record cannot be wiped by accident.

*Priority:* Must · *Status:* Done (backend: soft delete, restore, purge guard with CSV, batch corrections; app: delete with reason, Deleted items and restore, Clear all removed from History, batch ID correction from the Batch view)

- A single record can be deleted with a reason and is restorable from Deleted items for 30 days.
- Clear all history is removed from the History screen and only works with `CERAFLAW_ALLOW_PURGE=true`, after an automatic CSV export.
- Batch ID corrections keep the previous value and who changed it.

### CF-2509 API key for station access

**As a** Maintainer, **I want** the station API to require a key, **so that** phones on plant Wi-Fi can use it and nobody else can.

*Priority:* Must · *Status:* Done (backend: API key check with lockout; app: Settings key field sends `X-API-Key`, stored with `flutter_secure_storage` (keychain / keystore)) (supersedes CF-1008)

- Given `CERAFLAW_API_KEY` is set, then every `/api/*` route except `/api/health` returns 401 without a matching `X-API-Key` header.
- The app stores the key in Settings (secure storage on mobile) and sends it on every request.
- The key is never written to logs, exports or history.

### CF-2510 Release licence and store readiness

**As a** Plant manager, **I want** the release to comply with model and app-store licences, **so that** I can legally sell and distribute the app.

*Priority:* Must · *Status:* In progress (Sprint 2): licence decided, AGPL-3.0 (ADR 0014). the app and API link to the source. Still to do: licence list for the bundled Python packages, signed builds, store metadata

- Given the release uses Ultralytics weights, then a written decision (commercial licence, AGPL release or another detector) is recorded in an ADR and a dependency licence list is published.
- Signed iOS, Android, macOS, Windows and Linux builds come from the same tag, with store metadata, privacy declarations and screenshots ready.

### CF-2511 Override a RETAKE with a reason

**As a** Supervisor, **I want** to continue when the quality gate rejects a usable photo, **so that** a dark or patterned glaze does not block a spot-check.

*Priority:* Could · *Status:* To do (V25)

- Given the quality gate returns RETAKE, when a supervisor overrides it with a reason, then the result is saved with the override flag, who, when, the original gate reason and the verdict; operators cannot override.
