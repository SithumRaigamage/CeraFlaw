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
| **Tampering / Path Traversal** | Malicious `model` name in `POST /api/models/select` (e.g. `../../etc/passwd`) | `candidate = (models_dir / name).resolve()` verified against `models_dir.resolve()` and `.is_file()` before loading. |
| **Injection (SQLi)** | Crafted `batch_id` or `tile_size` strings | All SQLite operations in `Database` use `?` parameterized queries; zero string interpolation of user values. |
| **Denial of Service (DoS)** | Oversized or corrupt image payloads to `POST /api/inspect/image` | Decode via `cv2.imdecode` with null check (returns `400`); client resizes uploads to max `1600 px`; recommend reverse-proxy `client_max_body_size` in production. |
| **State Corruption / Race** | Switching models or starting a second run while `DetectionWorker` is active | `worker.running` guard returns `409 Conflict` on double-start or model-switch; `Database` uses `threading.Lock`. |
| **Information Disclosure** | Stack traces or internal paths leaked on API failure | Controlled JSON `{"error": "..."}` responses; internal exceptions logged server-side via `logging`. |
| **Spoofing / LAN Exposure** | Unauthenticated API when bound to `0.0.0.0` for mobile LAN access | Intended for trusted factory/office VLANs. For multi-site or public networks, place behind TLS + token auth (API Gateway / reverse proxy). |

---

## 3. Mobile & Client Security Controls

- **iOS Permissions:** `NSCameraUsageDescription` and `NSPhotoLibraryUsageDescription` declared in `Info.plist` with least-privilege purpose strings.
- **No Arbitrary Process Termination on Mobile/Web:** Removed `dart:io` `exit(0)` from primary navigation so mobile OS lifecycle and browser sandboxes are respected.
- **Offline Resilience:** `CeraFlawApi` enforces a `5s` request timeout and surfaces clean `ApiException` messages without crashing the UI.

---

## 4. Licensing & Compliance

- **Application Code:** MIT License (`LICENSE`).
- **YOLO Weights (`ultralytics`):** Subject to AGPL-3.0 unless an Ultralytics Enterprise license is acquired. Commercial closed-source distribution requires either an Enterprise license or swapping the detector backend to a permissively licensed runtime (e.g. ONNX Runtime / Apache-2.0 detector).
