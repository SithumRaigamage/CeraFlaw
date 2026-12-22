# Security Architecture & Threat Model

**Role:** Engineering Manager & Technical Lead  
**Scope:** Trust boundaries, STRIDE threat analysis, input/file-system controls, LAN deployment hardening, and open-source licensing compliance.

---

## 1. System Trust Boundaries

```mermaid
flowchart LR
  subgraph Untrusted["Untrusted / External Inputs"]
    CAM["Camera / Video Stream"]
    CLIENT["Mobile / Desktop / Web Client"]
  end

  subgraph Boundary["Flask API Boundary (Port 5000)"]
    VAL["Input & Image Validation"]
    PATH["Path Containment Check"]
    CORS["CORS Middleware"]
  end

  subgraph Trusted["Trusted Backend Core"]
    YOLO["Ultralytics YOLO Inference"]
    DB["SQLite (Parameterized Queries)"]
    FS["models/*.pt (Read-Only)"]
  end

  CAM --> YOLO
  CLIENT -->|HTTP/JSON| CORS --> VAL --> YOLO
  CLIENT -->|Model Select| PATH --> FS
  YOLO --> DB
```

---

## 2. STRIDE Threat Model & Mitigations

| Threat | Vector | Mitigation Implemented / Required |
|---|---|---|
| **Tampering / Path Traversal** | Malicious `model` name in `POST /api/models/select` (e.g. `../../etc/passwd`) | The name must equal its own basename and contain no `..`, NUL or separator; `candidate = (models_dir / name).resolve()` is then verified against `models_dir.resolve()` and `.is_file()` before loading. |
| **Injection (SQLi)** | Crafted `batch_id` or `tile_size` strings | All SQLite operations in `Database` use `?` parameterized queries; zero string interpolation of user values. |
| **Denial of Service (DoS)** | Oversized or corrupt image payloads to `POST /api/inspect/image` | Flask `MAX_CONTENT_LENGTH` rejects bodies over `CERAFLAW_MAX_UPLOAD_MB` (default 20) with a JSON `413` before decoding; `decode_image_bytes` also rejects payloads over the configured limit and images over `MAX_IMAGE_PIXELS` (40 million) pixels before conversion; decode via `cv2.imdecode` with null check (returns `400`); client resizes uploads to max `1600 px`. Inference is serialised by a lock, so parallel uploads queue instead of loading extra model copies. Each open `/api/detection/stream` holds one of Waitress's 8 threads, so the backend serves at most 4 at once (`MAX_STREAM_CLIENTS`) and answers more with `503`; the slot is released when the viewer disconnects, even before the first frame (tested). |
| **State Corruption / Race** | Switching models or starting a second run while `DetectionWorker` is active | Start, stop, model switch and threshold changes run under one `RLock` in `app.py`, so concurrent requests cannot create two runs (tested); `409 Conflict` on double-start, model-switch or threshold change during a run; `Database` uses `threading.Lock`; the worker publishes counts as snapshots under its own lock. |
| **Information Disclosure** | Stack traces or internal paths leaked on API failure | Controlled JSON `{"error": "..."}` responses, including global handlers for 404/405/413 and unhandled exceptions (generic "Internal server error"; stack trace logged server-side via `logging`). |
| **Tampering with verdict rules** | `PUT /api/settings/thresholds` raising `fail` so defects pass, or `POST /api/inspections/{id}/resolve` overriding a REVIEW | Values validated together (`0 < detection <= review <= fail <= 1`) and logged; every record stores the thresholds, rule version and model SHA-256 used, and a resolution never changes `ai_verdict`, so tampering stays visible in history and CSV exports. `resolved_by` is self-declared until API keys / sign-in exist (CF-2509), so these routes inherit the LAN-exposure risk below. |
| **Information Disclosure / Tampering (backups)** | `GET /api/backups/{name}` returns the whole database; a crafted name could try to read other files | Only names matching `ceraflaw-backup-<UTC stamp>[-N].zip` inside the backup folder are served (traversal tested); the routes sit behind `CERAFLAW_API_KEY` like every `/api/*` route. There is no restore endpoint: restore runs offline from the CLI, verifies SHA-256 checksums and SQLite integrity first, keeps the previous files, and extracts only flat `images/*.jpg` names (zip-slip tested). Backups are not encrypted; keep `CERAFLAW_BACKUP_DIR` on a disk or share with restricted access. |
| **Repudiation / data loss** | Disk failure or deletion wipes the QC history | Nightly backups with retention and catch-up after downtime (CF-2308); `last_error` in `GET /api/backups` shows failed backups. |
| **Spoofing / LAN Exposure** | Unauthenticated API when bound to `0.0.0.0` for mobile LAN access | Intended for trusted factory/office VLANs. The iOS app allows plain HTTP only to local-network hosts (`NSAllowsLocalNetworking` in `Info.plist`); HTTPS rules for internet hosts are unchanged. When `CERAFLAW_API_KEY` is set, `OPTIONS` preflight requests are exempt so CORS keeps working for web clients. The backend logs a warning when it binds to a non-localhost host without an API key or with open CORS. For multi-site or public networks, place behind TLS + token auth (API Gateway / reverse proxy). |

---

## 3. Mobile & Client Security Controls

- **iOS Permissions:** `NSCameraUsageDescription` and `NSPhotoLibraryUsageDescription` declared in `Info.plist` with least-privilege purpose strings.
- **Android Permissions:** only `INTERNET` is declared; photo capture and gallery access go through the system picker, so no `CAMERA` or storage permission is required.
- **No Arbitrary Process Termination on Mobile/Web:** Removed `dart:io` `exit(0)` from primary navigation so mobile OS lifecycle and browser sandboxes are respected.
- **Offline Resilience:** `CeraFlawApi` enforces a `5s` request timeout and surfaces clean `ApiException` messages without crashing the UI.
- **Secure Storage:** the station API key is stored with `flutter_secure_storage` (OS keychain / keystore) on mobile and desktop when available, instead of plain preferences.

---

## 4. Licensing & Compliance

- **Application Code:** MIT License (`LICENSE`).
- **YOLO Weights (`ultralytics`):** Subject to AGPL-3.0 unless an Ultralytics Enterprise license is acquired. Commercial closed-source distribution requires either an Enterprise license or swapping the detector backend to a permissively licensed runtime (e.g. ONNX Runtime / Apache-2.0 detector).
