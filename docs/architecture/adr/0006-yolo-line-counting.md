# 0006. YOLO detection with centroid tracking and a counting line

- Status: Accepted
- Date: 2026-12-18

## Context

Tiles move along a conveyor, so the same defect appears in many frames. Counting
every detection would massively over-count.

## Decision

Detect with an Ultralytics YOLOv8 model, keep a separate centroid tracker per defect
type to give each defect a stable ID, and count an ID once when its centre comes within
`CERAFLAW_LINE_OFFSET` pixels of a vertical counting line at `CERAFLAW_LINE_X`.

## Consequences

Simple and fast on CPU. Accuracy depends on frame rate relative to conveyor speed: if a
defect moves more than 35 px between frames the tracker can assign a new ID, and if it
jumps across the line band it can be missed. Counts are defects, not defective tiles
(see CF-906). A stronger tracker (ByteTrack via Ultralytics) is a future option.
