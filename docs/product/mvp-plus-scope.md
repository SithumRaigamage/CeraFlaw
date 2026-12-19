# MVP+ release scope

**Role:** Senior Business Analyst & Product Owner
**Date:** 2026-12-19
**Inputs:** [business analysis](business-analysis.md), [user stories](user-stories.md),
[2.0 backlog](backlog-v2.md), and the code on `feature/ground-yp-development`
(`detector.py`, `db.py`, `app.py`, `history_screen.dart`).

MVP+ is the next sprint's release: the smallest set of changes that makes the PASS /
REVIEW / FAIL result trustworthy enough to sell, and that makes every result traceable to a
batch, a shift, a person and a model. Accounts, cloud sync, on-device models and MLOps stay
in the 2.0 backlog.

New stories use a new epic, **25. Verdict integrity and traceability** (CF-25xx), so the
1.x and 2.0 numbering is untouched.

---

## 1. Audit findings

### 1.1 Documentation does not match the product

| # | Finding | Evidence | Fix |
|---|---|---|---|
| A1 | `user-stories.md` has no stories for Photo Spot-Check, the Dashboard, verdicts or the Inspect hub, though all are built. | `POST /api/inspect/image`, `dashboard_screen.dart`, `inspect_hub_screen.dart` | Add them as Done/Partial (CF-25xx below or CF-12xx). |
| A2 | CF-504 and CF-505 are marked *To do* but are partly built: History has a source/verdict filter and a "Copy CSV" dialog. | `history_screen.dart:36`, `:104` | Mark Partial and list the gaps (no batch/date search, no saved file). |
| A3 | The business analysis says history is "searchable by Batch ID" and CSV is exported. Neither is true yet. | same | Correct the doc or ship M5/M8. |
| A4 | AS-IS vs TO-BE claims (3 to 7% revenue loss, 17 ms/frame) have no source or benchmark attached. | business-analysis.md §1, §3 | Cite a source or mark as hypothesis before any marketing use. |

### 1.2 The backlog is not a release plan

- **52 of 121 stories are Must.** A Must list that large cannot be sequenced; it hides the
  few things that block a sale. MVP+ below narrows it to 9 Musts.
- **No story owns the verdict rules.** They live only in a table in the business analysis.
  CF-1602 then describes a different rule ("any defect above the severity threshold"), so
  two documents disagree.
- **No story for adjudicating REVIEW.** REVIEW is created but nobody can resolve it.
- **No interim operator identity.** Every traceability story waits for CF-1301 (sign-in),
  which is a large cloud piece. A typed operator name would unblock traceability now.
- **API protection is a Could (CF-1008)**, but a phone talking to a station over plant
  Wi-Fi with no key is the mobile product. It should be a Must for MVP+.
- **Few non-functional criteria** for the mobile path: upload size limits, HEIC photos from
  iPhones, EXIF rotation, spot-check response time.
- **No Definition of Done** or release slicing in the backlog (only in the roadmap phases).

### 1.3 Behaviour in the code that contradicts the business rules

| # | Problem | Where | Impact |
|---|---|---|---|
| C1 | Line runs use a different verdict: any defect at all = FAIL, never REVIEW. | `db._compute_verdict` | A run of 5,000 tiles with one chip is FAIL. Line and spot-check verdicts mean different things. |
| C2 | A started run is inserted with `verdict = 'PASS'` and zero counts. If the backend crashes, it stays PASS forever. | `db.start_inspection` + schema default | Crashed runs inflate the pass rate. |
| C3 | Three unrelated thresholds: detection 0.25, severity 0.40/0.65, verdict 0.60. A 0.62 detection is FAIL but labelled "medium". | `config.py`, `detector.py:157`, `:194` | The UI can show FAIL next to a "medium" defect. |
| C4 | Any crack, even at 0.26 confidence, is FAIL with no REVIEW. | `detector.py:194` | Low-confidence crack false alarms on veined glazes become hard rejects. |
| C5 | Two overlapping boxes on one defect count as 2 and force FAIL. | `detector.py` (no cross-class de-duplication) | Over-rejection. |
| C6 | A blurred, dark or empty photo with no detections is PASS. | `inspect_image` | The worst failure mode for a QC product: a false PASS. |
| C7 | "Try Sample Tile" saves to production history by default. | `app.py:219` (`save` defaults to true) | Demo data pollutes KPIs and audit exports. |
| C8 | Summary counts REVIEW as fail; the History "Fail" filter also shows REVIEW. | `db.summary`, `history_screen.dart:112` | Pass rate and fail list are both misleading. |
| C9 | No model name, thresholds, operator, station or image are stored with a record. | `inspections` table | A verdict cannot be re-explained later. |
| C10 | "Clear all history" deletes everything with one confirm; history is capped at 500 rows. | `DELETE /api/history`, `list_inspections(limit=500)` | Traceability can be destroyed or silently truncated. |

---

## 2. Missing edge cases

### 2.1 PASS / REVIEW / FAIL rules

| # | Edge case | Proposed rule |
|---|---|---|
| V1 | Image is blurred, too dark, over-exposed, or has no tile in frame. | Return **RETAKE** (not a verdict); nothing is saved as PASS. |
| V2 | Confidence exactly 0.60. | Define bounds explicitly: FAIL when `>= fail_conf`; REVIEW when `review_conf <= c < fail_conf`. |
| V3 | Single crack below `fail_conf`. | REVIEW, not FAIL (decision D1; `CERAFLAW_CRACK_ALWAYS_FAILS`, default false). |
| V4 | Two detections whose boxes overlap (IoU > 0.5), any class. | Merge into one defect, keep the higher confidence. |
| V5 | Two low-confidence detections far apart. | Keep `total >= 2` = FAIL only when both are `>= review_conf`; detections below `review_conf` are ignored for the verdict but kept as evidence. |
| V6 | More than one tile in the photo. | RETAKE with "One tile per photo", until multi-tile is supported. |
| V7 | Classes the model knows but CeraFlaw does not map. | Ignored, and logged with the record. |
| V8 | Model or class file changes between inspections. | Record model name, checksum and rule version on every result. |
| V9 | REVIEW never resolved. | Stays in an "Open reviews" queue; excluded from pass rate; flagged at shift handoff. |
| V10 | Human overrides a verdict. | Original AI verdict is kept; final verdict, who, when and reason are stored separately. |
| V11 | Line run verdict. | Without tile counting, a run is a batch disposition: PASS = 0 defects, FAIL = any confirmed crack or defects at or over `CERAFLAW_RUN_FAIL_DEFECTS` (default 5, decision D2), otherwise REVIEW. Replaced by per-tile verdicts when CF-1601/1602 land. |
| V12 | Run interrupted (crash, power loss, camera lost). | Status **INCOMPLETE**, no verdict, counts so far kept. |
| V13 | iPhone HEIC photo, EXIF rotation, image over 20 MB. | Accept HEIC/JPEG/PNG, apply EXIF orientation, reject over the limit with a clear message. |
| V14 | Demo video, sample tile or training mode. | Saved with `is_demo = true`, excluded from KPIs and exports by default. |
| V15 | Confidence exactly at `review_conf` (0.40). | A non-crack at 0.40 counts as review-level: one is REVIEW, two are FAIL; below 0.40 is ignored for the verdict. |
| V16 | Thresholds or model change while a line run is in progress. | The run keeps the thresholds and model recorded at start; the final verdict uses those saved values. |
| V17 | A line run stops after zero frames were processed. | Status INCOMPLETE, never PASS. |
| V18 | Model fails to load or classes do not match. | Error with no verdict; nothing saved; never PASS. |
| V19 | A crack appears in several frames with different confidences. | The tracker keeps one defect and the highest confidence seen. |
| V20 | One defect splits into two same-class boxes with IoU 0.3 to 0.5. | Merge same-class boxes with IoU >= 0.3 or containment. |
| V21 | A REVIEW resolved PASS gets new evidence on the same batch. | Resolution stays, batch disposition is recalculated, supervisor can reopen with a reason. |
| V22 | Corrupt, unreadable, animated or very small (< 320 px) image upload. | RETAKE or 400 with a plain message; nothing saved. |
| V23 | Old row from before the `is_demo` column existed. | Unknown old source is treated as production; a supervisor can mark a demo row. |
| V24 | A run is taken over at shift change. | Final verdict uses start thresholds for the whole run; operator change time is stored. |
| V25 | A supervisor must accept a photo the quality gate rejected (for example dark glaze). | Supervisor-only override with reason, who, when and original gate reason recorded. Never silent. |

### 2.2 Shift handoffs

| # | Edge case | Proposed rule |
|---|---|---|
| S1 | A line run is still running at shift change. | Handoff screen shows it; the incoming operator either takes it over (operator change recorded at that time) or finishes it. |
| S2 | Shift crosses midnight (22:00 to 06:00). | Shift is assigned by its start date; reports use the shift, not the calendar day. |
| S3 | Times are stored in UTC; plant is in local time. | Shift boundaries use the station's configured time zone; exports carry both UTC and local. |
| S4 | Open REVIEW items at shift end. | Listed on the handoff; the outgoing operator can resolve or hand over with a note. |
| S5 | Notes live in `notes.json` on one device. | Notes move to the backend so the next shift sees them on any device, and can link to a batch or inspection. |
| S6 | Nobody records who ran an inspection. | Operator name is required at shift start (typed until sign-in exists). |
| S7 | Handoff is skipped. | A shift summary is still generated automatically at shift end; acknowledgement is optional in MVP+. |
| S8 | Shift times change (overtime, holidays). | Records keep the shift name they were tagged with; changing the calendar does not re-tag history. |
| S9 | One run spans two or three shifts. | Run belongs to its start shift; later handoffs show it as a carry-over. |
| S10 | Open REVIEWs are older than the last shift. | Shown on every handoff until resolved, with age in shifts. |
| S11 | A shift has no inspections. | Handoff shows "No inspections this shift" with shift name and dates. |
| S12 | Handoff is viewed offline or after a restart. | Built from stored records on any device; no live event needed. |
| S13 | Operator name is missing or changed mid-shift. | Name required before shift start; change requires new name and logs time; old records keep the old name. |
| S14 | Station clock drifts or daylight saving jumps. | Warn when clock differs by more than a few minutes; shifts use configured time zone and stored shift names. |
| S15 | Notes have no author or a safety issue is left open. | Notes store author and time; "carry over" flag keeps an unresolved note on later handoffs. |

### 2.3 Batch traceability

| # | Edge case | Proposed rule |
|---|---|---|
| B1 | `B-001`, `b-001` and `B001` (with a trailing space) are different batches today. | Normalise: trim, upper-case, collapse spaces; optional configurable pattern (regex). |
| B2 | One batch has several line runs and spot-checks. | Batch view aggregates all of them with one batch disposition. |
| B3 | The same batch is recorded with two tile sizes. | Warn on start; allow with a reason. |
| B4 | Spot-check on a batch that was never run on the line (warehouse, returns). | Allowed; batch is created on first record and marked by source. |
| B5 | Batch ID typed wrong. | Supervisor can correct it; the original value is kept in the change history. |
| B6 | Records deleted. | Soft delete with reason; hard "clear all" removed from the normal UI. |
| B7 | More than 500 records. | Paginate; batch search hits the whole database. |
| B8 | Evidence for a customer complaint months later. | Annotated image saved with each spot-check; model version and thresholds stored with each record. |
| B9 | Non-breaking spaces, zero-width characters or tabs in a pasted batch ID. | Remove all whitespace and invisible characters, trim, upper-case, collapse inner spaces. |
| B10 | Old rows saved before normalisation (`b-001` and `B-001` both exist). | Do not rewrite automatically; search matches both; supervisor merge is logged. |
| B11 | A batch has records from several lines, stations, shifts or days. | Batch view groups them; disposition covers all of them. |
| B12 | A new record is added to a finished or shipped batch. | Allowed; disposition recalculated and change logged. |
| B13 | A batch has only demo or soft-deleted records. | Excluded from counts; batch view shows "No production records", not PASS. |
| B14 | Batch ID has `/`, `..`, quotes or is too long. | Reject on input; encode and validate on the server. |
| B15 | An exported report is used months later in a claim. | Report includes record IDs, rule version, model name and checksum, and export time. |

---

## 3. MVP+ scope (next sprint)

Sizing assumes one backend developer, one Flutter developer and one docs/QA owner over
two weeks, matching the project's three threads.

### Must (release blockers)

#### CF-2501 One verdict engine with stored provenance

**As a** Supervisor, **I want** every PASS / REVIEW / FAIL to come from the same documented
rules and to record how it was reached, **so that** results are consistent and defensible.

- Given a spot-check or line run, then the verdict is computed by one `verdict.py` module, not by `detector.py` and `db.py` separately.
- Thresholds `review_conf` (default 0.40) and `fail_conf` (default 0.60) come from `Config` / `CERAFLAW_*`, and severity labels use the same thresholds (no 0.65).
- Rules follow the table in section 6 (D1, D2): boundaries per V2, overlapping boxes merged (V4), non-crack detections below `review_conf` do not affect the verdict (V5), cracks from the detection threshold up are at least REVIEW.
- Line runs use the interim rule D2 with `CERAFLAW_RUN_FAIL_DEFECTS` (default 5).
- Each record stores `ai_verdict`, `rule_version`, `review_conf`, `fail_conf`, `model_name` and `model_sha256`.
- pytest covers every row of the rules table, including exact boundary values.

#### CF-2502 Never report PASS for a run or photo that was not inspected

**As a** Supervisor, **I want** crashed runs and unusable photos kept out of the pass rate,
**so that** a PASS always means a tile was actually checked.

- Given a run is started, then it is stored with `status = running` and no verdict; on stop it becomes `completed` with a verdict.
- Given the backend restarts with a run still `running`, then that run becomes `incomplete` with counts so far, and the app shows it as INCOMPLETE.
- Given a photo fails the quality check (blur score, mean brightness, over-exposure), then the API returns `RETAKE` with a reason and nothing is saved.
- The migration converts existing rows with `ended_at IS NULL` to `incomplete`.

#### CF-2503 Resolve REVIEW results

**As a** Supervisor, **I want** to confirm a REVIEW as PASS or FAIL with a reason, **so that**
borderline tiles get a final decision and the record shows who made it.

- Given a REVIEW record, when I choose Pass or Fail and enter a reason, then `final_verdict`, `resolved_by`, `resolved_at` and `reason` are saved and `ai_verdict` is unchanged.
- History shows an "Open reviews" filter; the Fail filter shows only FAIL.
- Dashboard KPIs show PASS, REVIEW (open), FAIL and INCOMPLETE separately; pass rate = PASS / (PASS + FAIL) using final verdicts.

#### CF-2504 Normalised batch IDs and a batch view

**As a** Supervisor, **I want** each batch to have one ID and one page that lists every run
and spot-check, **so that** I can trace a batch from line to warehouse.

- Batch IDs are trimmed, upper-cased and space-collapsed before saving (B1); an optional `CERAFLAW_BATCH_PATTERN` rejects non-matching IDs with a message.
- `GET /api/batches/{id}` returns all records, counts by verdict and a batch disposition (worst final verdict, open REVIEW shown).
- Starting a batch with a different tile size from its earlier records shows a warning (B3).
- History search by batch ID and date range queries the database, with pagination (B7).

#### CF-2505 Operator, station and shift on every record

**As a** Supervisor, **I want** to know who, where and in which shift each result was
produced, **so that** shift handoffs and audits do not depend on memory.

- At app start (or shift start) the operator types their name; it is sent with every inspection until sign-in replaces it.
- Each station has a configurable `CERAFLAW_STATION_NAME`; spot-checks record the device name.
- Shifts come from `CERAFLAW_SHIFTS` (default `A=06:00-14:00,B=14:00-22:00,C=22:00-06:00`, decision D3), overnight allowed (S2), in `CERAFLAW_TIMEZONE` (S3); each record is tagged with its shift at start time.

#### CF-2506 Shift handoff summary

**As an** incoming Inspector, **I want** a summary of the last shift, **so that** I know what
is running, what is unresolved and what was noted.

- Then a Handoff screen shows for the last shift: inspections by verdict, defects by type, any running run (S1), open REVIEWs (S4), INCOMPLETE runs and shift notes.
- Given a run is still running, then I can take it over (operator change is recorded with time) or finish it.
- The summary is available from the Dashboard on phone and desktop, and is generated even if nobody opens it (S7).

#### CF-2507 Evidence and demo separation for spot-checks

**As a** Supervisor, **I want** the annotated image kept with each saved spot-check and demo
results kept out of production data, **so that** I can show evidence and trust the KPIs.

- Given a saved spot-check, then its annotated JPEG is stored under the data folder and served by `GET /api/inspections/{id}/image`; History opens it.
- Sample tile, demo video and training runs are saved with `is_demo = true` and excluded from KPIs, batch views and exports unless "Show demo data" is on (V14).
- Uploads accept JPEG, PNG and HEIC, apply EXIF orientation, and reject files over 20 MB with a message (V13).

#### CF-2508 Protect history from loss

**As a** Supervisor, **I want** deletions to be deliberate and reversible, **so that** the
production record cannot be wiped by accident.

- Single records can be deleted with a reason and go to Deleted items for 30 days (CF-506 + CF-2204 lite).
- "Clear all history" is removed from History and only available with `CERAFLAW_ALLOW_PURGE=true`, after an automatic CSV export.
- Batch ID corrections keep the previous value and who changed it (B5).

#### CF-2509 API key for station access (raised from CF-1008)

**As a** Maintainer, **I want** the station API to require a key, **so that** phones on plant
Wi-Fi can use it and nobody else can.

- Given `CERAFLAW_API_KEY` is set, then every `/api/*` route except `/api/health` returns 401 without the `X-API-Key` header.
- The app stores the key in Settings (secure storage on mobile) and sends it on every request.
- Documented in `docs/architecture/security-architecture.md`.

### Should (do if Musts land early)

| ID | Story | Acceptance summary |
|---|---|---|
| CF-505 / CF-1805 | Export CSV to a file | Save/share a file (not a copy dialog) with current filters, UTC + local times, AI and final verdict, operator, shift, station, model; demo rows excluded. |
| CF-603 + S5 | Notes on the backend, linked to batch or inspection | Notes stored via `/api/notes`, visible on every device, shown on the batch page and handoff. |
| CF-1804 (lite) | Batch report PDF | One page per batch: disposition, verdict mix, defect counts, evidence images, model and rule version. |
| CF-1107 (lite) | Offline queue for phone spot-checks | Photos captured with no station connection are queued and sent when it returns; shown as Pending. |
| CF-2304 (lite) | Resume an INCOMPLETE run | App offers Resume or Finish for an INCOMPLETE run on that station. |
| CF-1709 | Empty, loading and error states | Every list has designed states with retry, on 390x844 and 1400x1000. |

### Could

| ID | Story |
|---|---|
| CF-305 | Banner and sound when a run passes its defect limit |
| CF-1209 | Scan batch barcode/QR to fill batch ID |
| CF-1205 | Live capture guidance (blur/glare hints before shooting) |
| CF-2506+ | Handoff acknowledgement by the incoming operator |
| CF-507 | Defect trend chart over time |

### Won't (this release)

Sign-in, roles and cloud sync (epic 13), on-device inference (CF-1201), tile counting and
per-tile line verdicts (CF-1601/1602, needs tracker and model work), MLOps registry
(epic 15), PLC/MES integrations (epic 20), multi-site fleet (epic 21).

---

## 4. Definition of Done for MVP+

- Behaviour covered by pytest (backend) and widget tests at 390x844 and 1400x1000 (app).
- `ruff check`, `ruff format --check`, `dart format`, `flutter analyze`, `flutter test` pass.
- Schema changes are additive migrations in `db.py` and documented in `docs/data/database.md`.
- New routes in `openapi.yaml`, `docs/api/README.md`, the Dart client and `FakeBackend`.
- New config in `Config`, `.env.example`, `docs/operations/configuration.md`.
- `user-stories.md` statuses and `CHANGELOG.md` `[Unreleased]` updated (also fixes A1, A2).
- An ADR for the verdict rules and the line-run disposition interim rule (V11).

## 5. Suggested split across threads

| Thread | Stories |
|---|---|
| Backend & ML | CF-2501, 2502, 2504 (API), 2505 (schema), 2507 (storage), 2508, 2509 |
| Mobile & Desktop UI | CF-2503, 2504 (batch page, search), 2505 (operator/shift entry), 2506, 2507 (image view, demo toggle), 2509 (key in Settings) |
| Docs, Security & QA | A1 to A4, ADR, API/DB/security docs, rule-table tests review, CHANGELOG |

## 6. Product decisions

Decided on 2026-12-19 on the product owner's behalf (Sithum asked for recommendations to
be taken). Recorded in [ADR 0010](../architecture/adr/0010-verdict-rules.md).

| # | Question | Decision | Why |
|---|---|---|---|
| D1 | Low-confidence crack: REVIEW or always FAIL? | A crack from 0.25 up to below 0.60 is **REVIEW**; 0.60 or more is **FAIL**. A crack is never ignored and never PASS. `CERAFLAW_CRACK_ALWAYS_FAILS=true` restores "any crack fails" for strict plants. | Veined and marble glazes give low-confidence crack false alarms; hard-rejecting them hurts trust in the product. REVIEW keeps a human in the loop without letting a real crack through. |
| D2 | Per-run defect limit for line FAIL (until tile counting) | Line run is **FAIL** if any counted crack is 0.60 or more, or the run's total counted defects reach `CERAFLAW_RUN_FAIL_DEFECTS` (default **5**). 1 to 4 defects and no confirmed crack is **REVIEW**; 0 is **PASS**. | A fixed small limit is easy to explain to supervisors and to configure per plant. It is an interim rule, replaced by per-tile verdicts and defect rate when CF-1601/1602 land. |
| D3 | Shift calendar | **Fixed daily shifts** for MVP+. Default three 8-hour shifts: A 06:00-14:00, B 14:00-22:00, C 22:00-06:00, set with `CERAFLAW_SHIFTS` in the station's time zone (`CERAFLAW_TIMEZONE`). Weekly calendars, holidays and overtime stay in CF-2106. | Covers most tile plants (continuous kiln lines run 3x8) with one setting and no admin UI. |

The full rules table now reads:

| Order | Condition (after quality gate and box merge) | Verdict |
|---|---|---|
| 1 | Photo fails blur, exposure or one-tile check | RETAKE (not saved) |
| 2 | Run not finished (crash, power loss) | INCOMPLETE |
| 3 | Any crack with confidence >= 0.60 | FAIL |
| 4 | Any defect with confidence >= 0.60 | FAIL |
| 5 | Spot-check: 2 or more defects with confidence >= 0.40 | FAIL |
| 5 | Line run: counted defects >= `RUN_FAIL_DEFECTS` (5) | FAIL |
| 6 | Any crack with confidence 0.25 to < 0.60 | REVIEW |
| 7 | Any other defect with confidence 0.40 to < 0.60 | REVIEW |
| 8 | Otherwise (no defect, or only non-crack detections < 0.40) | PASS |
