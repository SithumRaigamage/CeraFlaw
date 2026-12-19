# 0009. Mobile-first hybrid architecture

- Status: Accepted
- Date: 2026-12-18

## Context

The product owner wants phones to be the primary way people use CeraFlaw. Today the
desktop app is a thin client of a Python backend on the same LAN, and only that backend
can run the model. Phones bring portability, push notifications and cameras, but a
handheld phone cannot give consistent framing and speed on a moving conveyor, and
continuous inference drains battery.

## Decision

Adopt a hybrid architecture:

1. One Flutter codebase targets iOS, Android, tablets, desktop and web, with adaptive
   layouts and phone as the primary form factor.
2. Phones run the detection model on-device (Core ML on iOS, LiteRT/TFLite on Android,
   exported from Ultralytics) for handheld spot checks, offline.
3. Line stations keep the Python backend and fixed camera for continuous inspection.
   Phones discover and control them over the LAN.
4. A cloud service provides accounts, sync, image storage, dashboards, dataset
   management and model distribution. Clients work offline and sync later.

## Consequences

- Phones become useful on their own and as remotes, without forcing phone cameras onto
  the line.
- Adds a cloud service, auth and sync to build and operate, and app store releases.
- Models must be exported and validated per platform for every release.
- The REST API needs versioning (`/api/v2`) and authentication before phones use it over
  networks other than a trusted LAN.
- CeraFlaw code is MIT, but Ultralytics models are AGPL-3.0; this must be resolved (enterprise licence or another detector) before app store distribution.
