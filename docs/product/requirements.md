# Requirements

Functional requirements trace to [user stories](user-stories.md). "Shall" marks a
requirement for 1.0; "should" marks a target for later releases.

## Functional requirements

| ID | Requirement | Stories |
|---|---|---|
| FR-1 | The system shall detect edge chipping, surface defects and line/cracks in camera frames with a YOLO model. | CF-901 |
| FR-2 | The system shall count each tracked defect once, when its centre comes within a configurable distance of a vertical counting line. | CF-902 |
| FR-3 | The operator shall start an inspection with a batch ID and tile size, and finish it explicitly. | CF-201 to CF-204, CF-401 |
| FR-4 | The app shall show the annotated live image and live counts per type while an inspection runs. | CF-301, CF-302 |
| FR-5 | Every finished inspection shall be stored with batch ID, tile size, start and end time (UTC) and counts per type. | CF-401, CF-403 |
| FR-6 | Users shall view and clear production history from the app. | CF-501 to CF-503 |
| FR-7 | The app shall show whether the backend is reachable and let the user change its address. | CF-101, CF-102 |
| FR-8 | Users shall write and delete local notes. | CF-601, CF-602 |
| FR-9 | The backend shall expose a JSON REST API documented in [`docs/api/openapi.yaml`](../api/openapi.yaml). | all |
| FR-10 | All backend settings shall be configurable through `CERAFLAW_*` environment variables. | CF-1002, CF-1006 |
| FR-11 | Users should be able to filter and export history to CSV. | CF-504, CF-505 |
| FR-12 | The system should report tiles inspected and defect rate per batch. | CF-906 |

## Non-functional requirements

| ID | Category | Requirement |
|---|---|---|
| NFR-1 | Performance | With `model_n.pt` on a mid-range laptop CPU, the worker should process at least 10 frames per second at 1024x768. |
| NFR-2 | Responsiveness | API calls other than the stream shall answer within the app's 5 second timeout while detection runs. |
| NFR-3 | Latency | The live view shall refresh at least twice per second (500 ms poll). |
| NFR-4 | Reliability | A camera failure or model exception shall not stop the API; the reason is reported in `status.error`. |
| NFR-5 | Durability | An inspection that was started shall be saved when finished, even if the source ended on its own. |
| NFR-6 | Offline | The system shall run with no internet connection. |
| NFR-7 | Portability | The app shall run on macOS, Windows and Linux desktops; the backend on Python 3.11+ on the same platforms and in Docker (Linux). |
| NFR-8 | Usability | An operator shall be able to start an inspection in under 30 seconds with no command-line steps once the station is set up. |
| NFR-9 | Maintainability | Backend shall pass `ruff check`; frontend shall pass `dart format` and `flutter analyze` with no issues. CI enforces both. |
| NFR-10 | Testability | Backend logic (tracker, counter, worker, API, database) and app screens shall have automated tests that run without a camera or display. |
| NFR-11 | Security | The API binds to `127.0.0.1` by default. It has no authentication, so it shall only be exposed on a trusted network (see [SECURITY.md](../../SECURITY.md)). |
| NFR-12 | Data | History is stored in one SQLite file (`CERAFLAW_DB_PATH`) that can be backed up by copying it while the backend is stopped. |
| NFR-13 | Releases | Releases follow Semantic Versioning, are tagged `vX.Y.Z`, and record changes in `CHANGELOG.md`. |

## Constraints

- Camera frames are resized to 1024x768 before detection; the counting line position is in that coordinate space.
- One backend serves one camera and one inspection at a time.
- Docker on macOS and Windows cannot access USB cameras.
