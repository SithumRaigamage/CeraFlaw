# User stories

Stories are grouped by epic. Each has an ID, a priority (MoSCoW: **Must**, **Should**,
**Could**, **Won't for now**), a status checked against the code on `develop`, and
acceptance criteria in Given / When / Then form.

Status key: **Done** (built and tested), **Partial** (built, with gaps noted), **To do**.

Personas: *Inspector* (Nimal), *Supervisor* (Dilani), *Maintainer* (Kasun). See
[personas](personas.md).

To add a story, copy the template at the bottom, take the next free ID in its epic,
and keep the summary table in sync.

## Summary

| ID | Story | Priority | Status |
|---|---|---|---|
| CF-101 | See whether the backend is reachable | Must | Done |
| CF-102 | Change the backend address | Must | Done |
| CF-201 | Choose the tile size | Must | Done |
| CF-202 | Enter a batch ID | Must | Done |
| CF-203 | Start an inspection | Must | Done |
| CF-204 | Clear message when an inspection cannot start | Must | Done |
| CF-205 | Configure the list of tile sizes | Could | To do |
| CF-206 | Inspect a single tile photo (Photo Spot-Check) | Must | Partial |
| CF-301 | Watch the annotated live feed | Must | Done |
| CF-302 | See live counts per defect type | Must | Done |
| CF-303 | Know when the video source has ended | Should | Done |
| CF-304 | See detection errors while running | Should | Done |
| CF-305 | Audible or visual alert when defects exceed a threshold | Could | To do |
| CF-401 | Finish an inspection and save it | Must | Done |
| CF-402 | Not lose a run by navigating away | Must | Done |
| CF-403 | Keep the run when the source ends on its own | Must | Done |
| CF-501 | View production history | Must | Done |
| CF-502 | Refresh history | Should | Done |
| CF-503 | Clear all history | Should | Done |
| CF-504 | Filter and search history | Should | Partial |
| CF-505 | Export history to CSV | Should | Partial |
| CF-506 | Delete a single inspection | Could | Done (via CF-2508) |
| CF-507 | See defect trends over time | Could | To do |
| CF-508 | See quality KPIs on a dashboard | Should | Partial |
| CF-601 | Write shift notes | Should | Done |
| CF-602 | Delete a note | Should | Done |
| CF-603 | Link a note to an inspection | Could | To do |
| CF-701 | Switch to dark mode | Could | Done |
| CF-702 | Choose camera and counting line from the app | Should | To do |
| CF-801 | Read the user manual in the app | Should | Done |
| CF-802 | Quit the app from the home screen | Could | Done |
| CF-901 | Detect three defect types | Must | Done |
| CF-902 | Count each defect once | Must | Done |
| CF-903 | Run detection without blocking the API | Must | Done |
| CF-904 | Stream the annotated feed | Should | Done |
| CF-905 | Keep the server alive when detection crashes | Must | Done |
| CF-906 | Count defective tiles, not only defects | Should | To do |
| CF-907 | Save defect snapshots as evidence | Could | To do |
| CF-908 | Skip inference when nothing is moving | Could | Partial |
| CF-1001 | Start the backend with one command | Must | Done |
| CF-1002 | Configure everything by environment variables | Must | Done |
| CF-1003 | Run the backend in Docker | Should | Done |
| CF-1004 | Get desktop builds from a tagged release | Must | Done |
| CF-1005 | Trust CI before merging | Must | Done |
| CF-1006 | Swap the model without code changes | Must | Done |
| CF-1007 | Ship the backend with the desktop app | Should | Done |
| CF-1008 | Protect the API on a shared network | Could | Superseded by CF-2509 |
| CF-2308 | Back up and restore the inspection history | Must | Done |

---

## Epic 1: Backend connection

### CF-101 See whether the backend is reachable

**As an** Inspector, **I want** the home screen to show whether the app can reach the backend, **so that** I know the station is ready before I start.

*Priority:* Must · *Status:* Done (`BackendStatus` widget, `GET /api/health`)

- Given the backend is running, when I open the home screen, then I see "Backend connected" in green.
- Given the backend is not running, when I open the home screen, then I see "Backend offline" and the Start tile still opens, so I can retry once it is up.

### CF-102 Change the backend address

**As a** Maintainer, **I want** to set the backend URL in Settings, **so that** the app can talk to a backend on another machine.

*Priority:* Must · *Status:* Done (`SettingsScreen`, stored with shared_preferences)

- Given I enter a URL and press Save, then the address is stored and used for all later requests without restarting the app.
- Given I save an empty address, then the default `http://127.0.0.1:5000` is used.

## Epic 2: Start an inspection

### CF-201 Choose the tile size

**As an** Inspector, **I want** to pick the tile size from pictures, **so that** each run records what was produced.

*Priority:* Must · *Status:* Done

- Given I am on the Start screen, then I see 30x30, 30x60, 60x60 and 60x120 cm tiles.
- When I tap one, then it is highlighted and any previous choice is cleared.
- Given I press Start without choosing a size, then I see "Select a tile size" and nothing starts.

### CF-202 Enter a batch ID

**As an** Inspector, **I want** to type the batch ID, **so that** history shows which batch each run belongs to.

*Priority:* Must · *Status:* Done

- Given the batch ID is empty or only spaces, when I press Start, then I see "Enter a batch ID".
- Leading and trailing spaces are removed before saving.
- Pressing Enter in the field starts the inspection.

### CF-203 Start an inspection

**As an** Inspector, **I want** one button to start detection, **so that** the line can run without delay.

*Priority:* Must · *Status:* Done (`POST /api/detection/start`)

- Given a valid size and batch ID, when I press Start inspection, then the button shows progress, the backend starts detection and the Detecting screen opens.
- Given detection is already running, then the backend refuses with 409 and the app explains why.

### CF-204 Clear message when an inspection cannot start

**As an** Inspector, **I want** a plain explanation when starting fails, **so that** I know what to fix.

*Priority:* Must · *Status:* Done

- Given the backend is unreachable or returns an error, then a dialog titled "Could not start detection" shows the backend's message, and I stay on the Start screen with my inputs kept.

### CF-205 Configure the list of tile sizes

**As a** Maintainer, **I want** to set the tile sizes the line produces, **so that** operators only see relevant sizes.

*Priority:* Could · *Status:* To do

- Given I edit the tile size list (in Settings or backend config), then the Start screen shows exactly that list.

### CF-206 Inspect a single tile photo (Photo Spot-Check)

**As a** Field inspector, **I want** to inspect one tile from a photo or upload and get a verdict, **so that** I can spot-check tiles away from the line.

*Priority:* Must · *Status:* Partial (`POST /api/inspect/image`, `inspect_hub_screen.dart`; verdict rules and provenance done in CF-2501 (`verdict.py`); photo quality gate RETAKE and operator field done in CF-2502/CF-2505; demo separation and evidence image view still open in CF-2507)

- Given a batch ID, a tile size and a photo (camera, gallery or sample tile), when I inspect, then I see the annotated image, each defect with type and confidence, and a PASS, REVIEW or FAIL verdict.
- The result is saved to history as a spot-check unless I choose not to save it.

## Epic 3: Live monitoring

### CF-301 Watch the annotated live feed

**As an** Inspector, **I want** to see the camera image with boxes around defects and the counting line, **so that** I can confirm the system sees what I see.

*Priority:* Must · *Status:* Done (polls `GET /api/detection/frame` every 500 ms)

- Given detection is running, then the feed updates at least twice a second with coloured boxes per defect type and a red counting line.
- Given no frame has arrived yet, then I see "Waiting for camera...".

### CF-302 See live counts per defect type

**As an** Inspector, **I want** counts for each defect type and a total, **so that** I can react to a bad batch.

*Priority:* Must · *Status:* Done

- Given detection is running, then edge chipping, surface defects, line/crack and total update with each poll.
- The batch ID and tile size are shown next to the counts.

### CF-303 Know when the video source has ended

**As an** Inspector, **I want** to be told when the camera or video stops, **so that** I don't watch a frozen image.

*Priority:* Should · *Status:* Done

- Given the source ends, then the screen shows "Video source ended." and Finish and save still works.

### CF-304 See detection errors while running

**As an** Inspector, **I want** errors (camera not found, model crash, backend lost) shown on screen, **so that** I can call maintenance.

*Priority:* Should · *Status:* Done

- Given the backend reports an error in status, or a poll fails, then the message is shown in red under the counts.

### CF-305 Alert when defects exceed a threshold

**As an** Inspector, **I want** a visual and sound alert when a batch's defect count passes a limit, **so that** I can stop the line early.

*Priority:* Could · *Status:* To do

- Given a threshold is set and the total passes it during a run, then the app shows a banner and plays a sound once.

## Epic 4: Finish and save

### CF-401 Finish an inspection and save it

**As an** Inspector, **I want** to finish a run and have its counts saved, **so that** the batch is on record.

*Priority:* Must · *Status:* Done (`POST /api/detection/stop`)

- When I press Finish and save, then a confirmation dialog appears.
- When I confirm, then detection stops, the run is saved with end time and counts, and I return to the home screen.
- If stopping fails, I stay on the screen and see the error.

### CF-402 Not lose a run by navigating away

*Priority:* Must · *Status:* Done

- Given detection is running, then the back gesture and back button are disabled on the Detecting screen; the only way out is Finish and save.

### CF-403 Keep the run when the source ends on its own

*Priority:* Must · *Status:* Done

- Given the video file ends or the camera disconnects, when I press Finish and save, then the run is still saved with the counts reached.

## Epic 5: Production history

### CF-501 View production history

**As a** Supervisor, **I want** a table of past inspections, **so that** I can review quality per batch.

*Priority:* Must · *Status:* Done (`GET /api/history`, newest first, up to 500 rows)

- Then I see batch ID, tile size, start time (local time), each defect count and total.
- Given there are none, then I see "No inspections yet".

### CF-502 Refresh history

*Priority:* Should · *Status:* Done

- When I press refresh, then the table reloads from the backend.

### CF-503 Clear all history

*Priority:* Should · *Status:* Done (`DELETE /api/history`)

- When I press clear, then I must confirm "This permanently deletes every saved inspection" before anything is deleted.

### CF-504 Filter and search history

*Priority:* Should · *Status:* Partial (batch ID search and filters for open REVIEW, FAIL, INCOMPLETE, line and spot-check in the app; no date or tile-size filter yet, see CF-2504)

- When I type a batch ID or choose a date range or tile size, then only matching inspections are shown.

### CF-505 Export history to CSV

**As a** Supervisor, **I want** to export history, **so that** I can use it in reports and spreadsheets.

*Priority:* Should · *Status:* Partial (`exportHistoryCsv` shows a copy dialog; saving to a file is not built)

- When I press Export, then a CSV with the visible rows and all columns is saved to a location I pick.

### CF-506 Delete a single inspection

*Priority:* Could · *Status:* Done via CF-2508 (`DELETE /api/inspections/{id}` with a reason, Deleted items and 30-day restore in the app)

- When I delete one row and confirm, then only that inspection is removed (needs `DELETE /api/history/{id}`).

### CF-507 See defect trends over time

*Priority:* Could · *Status:* To do

- Then I see a chart of defects per day and per type for a chosen period.

### CF-508 See quality KPIs on a dashboard

**As a** Supervisor, **I want** pass rate, total defects, top defect and a Pareto of defect types, **so that** I see quality at a glance.

*Priority:* Should · *Status:* Partial (`dashboard_screen.dart`; PASS, open REVIEW, FAIL and INCOMPLETE are shown separately with an Open Reviews KPI (CF-2503); demo runs are excluded from the backend summary and History by default, and History has a Show demo data toggle (CF-2507))

- Given saved inspections, then the dashboard shows inspections, pass rate, total defects, top defect type and counts per type.

## Epic 6: Notes

### CF-601 Write shift notes

*Priority:* Should · *Status:* Done (stored as `notes.json` in the app support folder)

- When I enter a title and message and press Add, then the note appears at the top with its time and survives restarts.

### CF-602 Delete a note

*Priority:* Should · *Status:* Done

### CF-603 Link a note to an inspection

*Priority:* Could · *Status:* To do

- When I add a note during or after a run, then I can attach it to that inspection and see it in history.

## Epic 7: Settings

### CF-701 Switch to dark mode

*Priority:* Could · *Status:* Done

- When I toggle Dark mode, then the whole app switches immediately and remembers it next launch.

### CF-702 Choose camera and counting line from the app

**As a** Maintainer, **I want** to pick the camera and set the counting line from the app, **so that** I don't edit environment variables on the line PC.

*Priority:* Should · *Status:* To do

- Then Settings lists available camera sources and lets me drag the counting line on a preview; the backend uses them on the next start.

## Epic 8: Help

### CF-801 Read the user manual in the app

*Priority:* Should · *Status:* Done (bundled `assets/manual.md`)

### CF-802 Quit the app from the home screen

*Priority:* Could · *Status:* Done

## Epic 9: Detection engine (backend)

### CF-901 Detect three defect types

*Priority:* Must · *Status:* Done

- Given a frame, then the model returns boxes classed as edge-chipping, surface-defect or line/crack above the confidence threshold; other classes are ignored.

### CF-902 Count each defect once

*Priority:* Must · *Status:* Done (centroid tracker per type, line crossing)

- Given a defect moves across the counting line over several frames, then it is counted exactly once.
- Different defect types are counted independently.

### CF-903 Run detection without blocking the API

*Priority:* Must · *Status:* Done (daemon worker thread, waitress with 8 threads)

- While detection runs, status, frame and history requests still answer within the app's 5 second timeout.

### CF-904 Stream the annotated feed

*Priority:* Should · *Status:* Done (`GET /api/detection/stream`, MJPEG)

### CF-905 Keep the server alive when detection crashes

*Priority:* Must · *Status:* Done

- Given the camera cannot open or the loop throws, then the API keeps running and `status.error` holds the reason.

### CF-906 Count defective tiles, not only defects

**As a** Supervisor, **I want** the number of tiles inspected and the number with at least one defect, **so that** I get a defect rate per batch.

*Priority:* Should · *Status:* To do

- Then each inspection stores tiles inspected, defective tiles and defect rate, shown live and in history.

### CF-907 Save defect snapshots as evidence

*Priority:* Could · *Status:* To do

- When a defect is counted, then a cropped image is saved with the inspection and viewable from history.

### CF-908 Skip inference when nothing is moving

*Priority:* Could · *Status:* Partial (`detect_motion` exists in `detector.py` but the worker does not use it yet)

- Given the conveyor is stopped, then the model is not run on identical frames, reducing CPU use.

## Epic 10: Installation, configuration and release

### CF-1001 Start the backend with one command

*Priority:* Must · *Status:* Done (`python -m ceraflaw`)

### CF-1002 Configure everything by environment variables

*Priority:* Must · *Status:* Done (`CERAFLAW_*`, see [configuration](../operations/configuration.md))

### CF-1003 Run the backend in Docker

*Priority:* Should · *Status:* Done (`backend/Dockerfile`, health check, `/data` volume)

### CF-1004 Get desktop builds from a tagged release

*Priority:* Must · *Status:* Done (`release.yml` builds macOS, Windows, Linux and a backend archive on `v*` tags)

### CF-1005 Trust CI before merging

*Priority:* Must · *Status:* Done (backend lint and tests, frontend format, analyze and tests, Docker build)

### CF-1006 Swap the model without code changes

*Priority:* Must · *Status:* Done (`CERAFLAW_MODEL_PATH`, `CERAFLAW_CLASSES_PATH`)

### CF-1007 Ship the backend with the desktop app

**As an** Inspector, **I want** the app to start its own backend, **so that** I open one program, not a terminal.

*Priority:* Should · *Status:* Done (ADR 0015)

- Given I install the desktop release, when I open it, then a bundled backend starts automatically and stops when I quit.

### CF-1008 Protect the API on a shared network

*Priority:* Could · *Status:* To do

- Given an API key is configured, then requests without it are refused with 401, and the app sends it from Settings.

### CF-2308 Back up and restore the inspection history

**As a** Maintainer, **I want** the station to back up its database and evidence images every night and let me restore one, **so that** a disk failure or mistake does not lose the QC history. (From [backlog v2](backlog-v2.md); design in [ADR 0013](../architecture/adr/0013-backups.md).)

*Priority:* Must · *Status:* Done

- Given backups are enabled, when the station time reaches `CERAFLAW_BACKUP_TIME` (or the backend starts after a missed slot), then it writes one zip with the database, the evidence images and a SHA-256 manifest, and deletes backups older than `CERAFLAW_BACKUP_RETENTION_DAYS`, always keeping the newest.
- Given a run is in progress, when a backup is taken, then it holds a consistent copy and the run is not interrupted.
- Given I open **More → Backups** in the app, then I see the schedule, the last error if any, and every backup, and I can start one now or verify one (checksums and SQLite integrity).
- Given I run `python -m ceraflaw.backup restore <file> --yes` with the backend stopped, then the backup is verified first, the current files are kept as `.pre-restore-<time>`, and evidence paths point at this machine's image folder; without `--yes` nothing changes.
- Given a backup name that is not a backup file (for example `../ceraflaw.db`), when it is requested from the API, then the answer is `404`.

---

## Template

```markdown
### CF-<epic><nn> <Short title>
**As a** <persona>, **I want** <capability>, **so that** <benefit>.
*Priority:* Must | Should | Could | Won't for now · *Status:* To do

- Given <context>, when <action>, then <outcome>.
```
