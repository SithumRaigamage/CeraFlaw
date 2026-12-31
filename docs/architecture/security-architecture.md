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
| **Denial of Service (DoS)** | Oversized or corrupt image payloads to `POST /api/inspect/image` | Flask `MAX_CONTENT_LENGTH` rejects bodies over `CERAFLAW_MAX_UPLOAD_MB` (default 20) with a JSON `413` before decoding; `decode_image_bytes` also rejects payloads over the configured limit and images over `MAX_IMAGE_PIXELS` (40 million) pixels before conversion. An image Pillow recognises but refuses (its own decompression-bomb limit, truncated or corrupt data) is rejected outright and never handed to the `cv2.imdecode` fallback, whose limit is about 1e9 pixels; only formats Pillow does not know fall back to OpenCV, with the same pixel cap and a null check (returns `400`) (tested); client resizes uploads to max `1600 px`. Inference is serialised by a lock, so parallel uploads queue instead of loading extra model copies. Each open `/api/detection/stream` holds one of Waitress's 8 threads, so the backend serves at most 4 at once (`MAX_STREAM_CLIENTS`) and answers more with `503`; the slot is released when the viewer disconnects, even before the first frame (tested). |
| **State Corruption / Race** | Switching models or starting a second run while `DetectionWorker` is active | Start, stop, model switch and threshold changes run under one `RLock` in `app.py`, so concurrent requests cannot create two runs (tested); `409 Conflict` on double-start, model-switch or threshold change during a run; `Database` uses `threading.Lock`; the worker publishes counts as snapshots under its own lock. |
| **Information Disclosure** | Stack traces or internal paths leaked on API failure | Controlled JSON `{"error": "..."}` responses, including global handlers for 404/405/413 and unhandled exceptions (generic "Internal server error"; stack trace logged server-side via `logging`). |
| **Tampering with verdict rules** | `PUT /api/settings/thresholds` raising `fail` so defects pass, or `POST /api/inspections/{id}/resolve` overriding a REVIEW | Values validated together (`0 < detection <= review <= fail <= 1`) and logged; every record stores the thresholds, rule version and model SHA-256 used, and a resolution never changes `ai_verdict`, so tampering stays visible in history and CSV exports. `resolved_by` is self-declared until API keys / sign-in exist (CF-2509), so these routes inherit the LAN-exposure risk below. |
| **Information Disclosure / Tampering (backups)** | `GET /api/backups/{name}` returns the whole database; a crafted name could try to read other files | Only names matching `ceraflaw-backup-<UTC stamp>[-N].zip` inside the backup folder are served (traversal tested); the routes sit behind `CERAFLAW_API_KEY` like every `/api/*` route. There is no restore endpoint: restore runs offline from the CLI, verifies SHA-256 checksums and SQLite integrity first, keeps the previous files, and extracts only flat `images/*.jpg` names (zip-slip tested). Backups are not encrypted; keep `CERAFLAW_BACKUP_DIR` on a disk or share with restricted access. |
| **Repudiation / data loss** | Disk failure or deletion wipes the QC history | Nightly backups with retention and catch-up after downtime (CF-2308); `last_error` in `GET /api/backups` shows failed backups. |
| **Spoofing / LAN Exposure** | Unauthenticated API when bound to `0.0.0.0` for mobile LAN access | Intended for trusted factory/office VLANs. Optional `CERAFLAW_API_KEY`: when set, every route except `GET /api/health` needs `X-API-Key`, including the deprecated `/` and `/get_counts` (they start and stop runs; before this review they bypassed the key). The key is compared in constant time as bytes (`hmac.compare_digest`), matching the UTF-8 bytes a client sends, so a non-ASCII header is a `401`, not a `500`. `OPTIONS` preflight requests are exempt so CORS keeps working for web clients. Wrong keys are logged with the client address (never the key). The backend logs a warning when it binds to a non-localhost host without an API key or with CORS set to `*`. For multi-site or public networks, place behind TLS + token auth (API Gateway / reverse proxy). All tested in `backend/tests/test_security.py`. |
| **Spoofing (brute force)** | Guessing a short `CERAFLAW_API_KEY` from another LAN machine | `AuthThrottle`: 10 *different* wrong keys from one client address within 60 s answer `429` with `Retry-After` until the window passes, even for the right key; other addresses are unaffected and `/api/health` stays open. A missing key and repeats of the same wrong key are not counted (only a SHA-256 digest is kept), because brute force needs distinct guesses and an app polling with a stale key must not lock out every operator behind the same NAT, proxy or Docker gateway. At most 10,000 addresses are tracked (least recent dropped first). All tested. The counter lives in memory and resets on restart. Behind a reverse proxy every client shares the proxy's address, so configure rate limiting on the proxy there. Use a long random key (`python -c "import secrets; print(secrets.token_urlsafe(24))"`). |
| **Cross-site requests from the operator's browser** | A web page the operator visits on the station PC scripts `http://127.0.0.1:5000` (CSRF-style start/stop/delete), or uses DNS rebinding to read responses | CORS now defaults to pages served from this machine only (`http(s)://localhost`, `127.0.0.1`, `[::1]`, any port), so other sites cannot read API responses; set `CERAFLAW_CORS_ORIGINS` to the web build's origin, or `*` to allow any. The desktop and mobile apps are not browsers and are unaffected. Requests whose `Host` is a name other than `localhost`, an IP literal or a name listed in `CERAFLAW_ALLOWED_HOSTS` get `403 Host not allowed`, which defeats DNS rebinding. The check runs on every bind: the Docker image binds `0.0.0.0` inside the container even when only the host's loopback is published, so the bind address proves nothing. IP literals stay allowed (phones using the station's LAN address, the Android emulator's `10.0.2.2`); `*` turns the check off. All tested. |

---

## 3. Mobile & Client Security Controls

- **iOS Permissions:** `NSCameraUsageDescription`, `NSPhotoLibraryUsageDescription` and `NSLocalNetworkUsageDescription` declared in `Info.plist` with least-privilege purpose strings. App Transport Security allows plain HTTP only to local-network hosts (`NSAllowsLocalNetworking`); there is no `NSAllowsArbitraryLoads`.
- **Android Permissions:** only `INTERNET` is declared; photo capture and gallery access go through the system picker, so no `CAMERA` or storage permission is required.
- **Android network and backups:** `res/xml/network_security_config.xml` permits cleartext HTTP, because the station serves HTTP on the plant LAN and Android blocks cleartext by default from API 28 (release builds could not reach the station before this review). Android cannot limit cleartext to private address ranges, so the API key and the backend's CORS/host checks remain the guard. HTTPS trusts only system CAs, not user-installed ones. `android:allowBackup="false"` keeps the backend address and the API key out of cloud and device-transfer backups.
- **macOS sandbox:** both entitlement files keep the App Sandbox with `network.client` and add only `files.user-selected.read-only`, which the photo picker needs to open a file the operator chooses. The bundled backend (ADR 0015) inherits this sandbox, so both files also have `network.server` and `device.camera`; it listens on `127.0.0.1` unless `station.env` says otherwise. There is no read-write file entitlement.
- **Web:** the browser enforces CORS; serve the web build from the station itself or list its origin in `CERAFLAW_CORS_ORIGINS`. There is no Content-Security-Policy yet (the CanvasKit renderer loads from a CDN and needs `wasm-unsafe-eval`); add one when the web build is hosted.
- **Config guard tests:** `frontend/test/platform_security_test.dart` fails if a permission, ATS exception, backup flag, trusted-CA setting or entitlement drifts from the above.
- **No Arbitrary Process Termination on Mobile/Web:** Removed `dart:io` `exit(0)` from primary navigation so mobile OS lifecycle and browser sandboxes are respected.
- **Offline Resilience:** `CeraFlawApi` enforces a `5s` request timeout and surfaces clean `ApiException` messages without crashing the UI.
- **Secure Storage:** the station API key is stored with `flutter_secure_storage` (OS keychain / keystore) on mobile and desktop when available, instead of plain preferences.

---

## 4. Automated Scanning (CF-2206)

`.github/workflows/security.yml` runs on every push and pull request as part of the
required **CI passed** check, and every Monday.

| Scan | Tool | Fails when |
|---|---|---|
| Python and Dart packages, direct and transitive | OSV-Scanner | An advisory scores 7.0 (CVSS high) or more, or has no score |
| Python packages, second source | pip-audit | Never on findings: it has no severity data, so it only reports in the job summary |
| Outdated Dart packages | `dart pub outdated` | Never on findings: reports in the job summary |
| Secrets in the whole Git history | gitleaks | Any secret is found |
| Backend and workflow code | CodeQL (`python`, `actions`) | A finding has security severity 7.0 or more |

- **Gate:** `backend/scripts/security_gate.py` applies the threshold. A missing or
  unreadable report fails, so a broken scan never looks like a clean one.
- **Accepting an advisory:** add it to `osv-scanner.toml` with a reason and an expiry
  date, only after checking that CeraFlaw does not use the affected code.
- **Leaked secret:** revoke it first. Removing the commit is not enough.
- **Not covered:** CodeQL has no Dart support, so the app relies on `flutter analyze`.
  The Docker base image's system packages and the native iOS, Android and desktop
  dependencies are not scanned.

---

## 5. Licensing & Compliance

- **Application Code:** MIT License (`LICENSE`).
- **YOLO Weights (`ultralytics`):** Subject to AGPL-3.0 unless an Ultralytics Enterprise license is acquired. Commercial closed-source distribution requires either an Enterprise license or swapping the detector backend to a permissively licensed runtime (e.g. ONNX Runtime / Apache-2.0 detector).
