# CeraFlaw 2.0 recommendations

This is the plan for taking CeraFlaw from a single-station desktop tool to a
mobile-first inspection product with a much better model. Every recommendation maps to
user stories in [v2 backlog](backlog-v2.md) (IDs `CF-11xx` to `CF-24xx`).

## Where the product is today

| Area | Today | Gap |
|---|---|---|
| Model quality | Default `model_n.pt`: precision 0.60, recall 0.46, mAP50 0.50 ([model card](../ml/model-card.md)) | Misses about half of defects. Dataset source, size and split are not recorded. No shared test set. |
| Platforms | Desktop app (macOS, Windows, Linux) + Python backend on the same LAN | No phone or tablet app. A phone can't inspect without a PC backend. |
| Users and data | No accounts; history in one local SQLite file | No roles, no multi-site data, no cloud backup, no audit trail. |
| Results | Defect counts per batch | No tiles inspected, defect rate, per-tile verdict, images of defects, or trends. |
| UI | Functional Material screens, polling at 2 fps | Not designed for the factory floor or for phones; no onboarding, charts or localisation. |
| Operations | Manual start of backend; one camera | No fleet view, health monitoring, OTA model updates or alerts. |

## 1. Make the phone the primary device

### Recommended architecture: hybrid, phone-first

```mermaid
flowchart LR
  phone[Phone / tablet app<br/>Flutter iOS + Android]
  model[On-device YOLO<br/>Core ML / LiteRT]
  line[Line station<br/>backend + fixed camera]
  cloud[CeraFlaw Cloud<br/>API, auth, sync, storage, training]
  phone --> model
  phone <-->|LAN: live line view, start/stop| line
  phone <-->|sync results, images, models| cloud
  line <-->|sync results, images, models| cloud
  web[Web dashboard<br/>Flutter web] <--> cloud
```

- **On-device inspection** on the phone: export the YOLO model to Core ML (iOS) and
  LiteRT/TFLite (Android) with Ultralytics and run it in the app. Use it for handheld
  spot checks, warehouse and returns inspection, and sites with no PC. Works offline.
- **Phone as the line remote**: the phone discovers line stations on the LAN, starts and
  stops inspections, watches the live feed and gets alerts. The fixed-camera backend
  stays for continuous high-speed line inspection, where a phone camera is not reliable.
- **Cloud service** for accounts, sync, image storage, dashboards, dataset management and
  model distribution. Phones and stations queue data offline and sync when online.
- **Keep one Flutter codebase** for iOS, Android, tablet, desktop and web, with adaptive
  layouts: phone (bottom navigation, one-hand use) → tablet → desktop/web (dashboard).

This was accepted by the product owner and is recorded in [ADR 0009](../architecture/adr/0009-mobile-first-hybrid.md).

### Why not phone-only?

A handheld phone can't give consistent framing, lighting and speed on a moving
conveyor, and continuous inference drains battery and overheats phones. Fixed cameras
remain the right tool for 100% line inspection; phones are the right tool for control,
review and spot checks.

## 2. Build a much better dataset

The single biggest lever on product quality is data. Recommended programme:

1. **Record what exists**: find the original training images and labels, document
   source, count per class, resolution and licence in a dataset card.
2. **Define a defect taxonomy with the plant**: keep the three classes but consider
   splitting into more useful classes (corner break vs edge chip, pinhole, glaze drop,
   colour spot, crawling, hairline crack, crack, scratch, shade variation), each with a
   written definition, example images and a severity scale. Decide the taxonomy before
   relabelling.
3. **Collect real data at scale** from the actual station and from phones: target at
   least 1,500 labelled instances per class, across every tile design, size, glaze and
   lighting condition, plus defect-free tiles (negatives) for false-positive control.
4. **Label well**: use one tool (Label Studio or CVAT self-hosted, or Roboflow), a
   labelling guide, two-person review on a sample, and track inter-annotator agreement.
5. **Fixed, versioned splits**: a frozen test set (never trained on) per tile family,
   and dataset versions tracked with DVC or the labelling tool's versioning.
6. **Grow it continuously** (active learning): operators flag misses and false alarms in
   the app; low-confidence detections are queued for labelling; each release retrains on
   the enlarged set.
7. **Augment and synthesise**: lighting, blur, rotation and glare augmentations; copy-paste
   of defect crops onto clean tiles; consider synthetic defects for rare classes.
8. **Evaluate like a product**: per-class precision/recall on the frozen test set, plus
   **per-tile** recall on recorded line video, and track them per model version.

Targets for 2.0: mAP50 ≥ 0.80 and per-tile recall ≥ 0.95 on the frozen test set for
the main classes, with a published model card per release.

Useful starting points for pre-training or benchmarking (check each licence first):
public ceramic tile defect sets on Roboflow Universe and Mendeley Data.

## 3. Upgrade the model and pipeline

- Retrain on a current Ultralytics model family (YOLO11 or YOLO26) and compare against
  the YOLOv8 models on the frozen test set before switching.
- Replace the custom centroid tracker with ByteTrack/BoT-SORT from Ultralytics.
- Count **tiles**, not only defects: detect the tile itself, give each tile a pass/fail
  verdict and grade, and compute defect rate per batch.
- Calibrate per station: a guided setup for camera position, counting line, lighting and
  pixel-to-mm scale so defects can be measured.
- Training pipeline in CI or the cloud: train, evaluate, produce a model card, require
  approval, then push the model to stations and phones.

## 4. Redesign the UI

- A design system (colour, type, spacing, components) with light, dark and high-contrast
  themes, large touch targets for gloved hands, and colour-blind-safe defect colours.
- Phone-first navigation: Home (today's summary), Inspect, History, Alerts, More.
- A live inspection screen built for glance-ability: big pass/fail and defect rate,
  tap a defect to see it, keep the screen awake.
- Onboarding, in-app help, localisation (English, Sinhala, Tamil first), accessibility
  (screen readers, dynamic type).

## 5. Add the features that make it a product

- Reporting: dashboards, trends, Pareto of defect types, shift and batch reports as PDF
  and CSV, scheduled email reports.
- Alerts: thresholds per batch or per hour, push notifications, escalation.
- Evidence: defect snapshots attached to inspections, shareable batch reports for
  customers.
- Integrations: PLC/reject signal, MES/ERP batch import, webhooks, public API.
- Multi-site: plants, lines, stations, cameras; fleet health; OTA model updates.
- Security: accounts, roles, SSO, audit log, encryption, data retention.

## 6. Phased plan

| Release | Theme | Main stories |
|---|---|---|
| 1.1 | Reporting on desktop (already planned) | CF-504, CF-505, CF-906 |
| 1.5 | Dataset and model foundation | Epic 14 (dataset), Epic 15 (MLOps), CF-1601 to CF-1604 |
| 2.0 | Mobile app MVP: phone as line remote + history + alerts, accounts and cloud sync | Epics 11, 13, 19 (Must stories), redesign core of Epic 17 |
| 2.1 | On-device inspection on phones | Epic 12 |
| 2.2 | Reports, analytics and evidence | Epic 18, CF-907 |
| 2.3 | Integrations and multi-site | Epics 20, 21 |
| Ongoing | Security, reliability, localisation | Epics 22, 23, 24 |

## Decisions needed from the product owner

1. ~~Confirm the hybrid phone-first architecture~~: accepted (ADR 0009).
2. Choose cloud hosting (for example Firebase/Supabase for speed, or a self-hosted
   API for plants that need on-premise data).
3. Agree the defect taxonomy with QC staff before relabelling.
4. Licensing: the code is MIT, but Ultralytics models and weights trained with them are
   AGPL-3.0 unless an Ultralytics Enterprise licence is bought. Decide before app store
   release whether to buy that licence, release under AGPL, or move to a
   permissively licensed detector.
5. App store accounts (Apple Developer, Google Play) and who publishes.
