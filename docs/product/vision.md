# Product vision

## Problem

Ceramic tile plants still rely heavily on people watching tiles on a conveyor to
spot chipped edges, surface blemishes and cracks. Manual inspection is tiring,
inconsistent between shifts, and leaves no reliable record of how many defects
each batch had. Defects found late cost more: tiles get packed, shipped and
returned.

## Product

CeraFlaw is an AI visual inspection station for ceramic tile lines. A camera
mounted over the conveyor feeds a YOLO object-detection model that finds three
defect types (edge chipping, surface defects and line/cracks). A tracker follows
each defect as the tile moves and counts it once when it crosses a counting line.
Operators run inspections per batch from a desktop app, watch the annotated live
feed and counts, and review production history afterwards.

## Who it is for

- **QC inspectors / line operators** who run inspections during a shift.
- **Line supervisors / QC managers** who review defect counts per batch.
- **Maintainers** who install, configure and extend the system.

See [personas](personas.md).

## Goals

1. Count every visible defect of the three supported types once per batch, in real time.
2. Make running an inspection a three-step job for an operator: pick tile size, enter batch ID, start.
3. Keep a durable history of every inspection, viewable from the app.
4. Run on ordinary hardware (a laptop or PC with a USB or network camera), fully offline.
5. Be easy to install, configure and maintain to a professional standard: tested, documented, released with versioned builds.

## Non-goals (for 1.0)

- Physically rejecting tiles (no PLC, reject-arm or conveyor control).
- Grading tiles into quality classes, or measuring tile dimensions and colour shade.
- Multi-camera or multi-line operation from one backend.
- User accounts, roles or remote/cloud access. The system assumes a trusted local network.
- Training models from inside the app. Models are trained offline and dropped into `backend/models/`.

## Success measures

| Measure | Target |
|---|---|
| Defect detection recall on the validation set | To be set once model metrics are recorded (see [model card](../ml/model-card.md)) |
| Live processing rate on a mid-range laptop CPU with `model_n` | At least 10 frames per second |
| Time for an operator to start an inspection | Under 30 seconds |
| Inspections lost because of a crash or source ending | Zero |
