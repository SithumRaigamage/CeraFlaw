# 0007. Polling for live status and frames

- Status: Accepted
- Date: 2026-12-18

## Context

The app needs live counts and the annotated image. Options were WebSockets,
server-sent events, an MJPEG stream, or polling.

## Decision

The app polls `GET /api/detection/status` and `GET /api/detection/frame` every 500 ms.
The backend also offers an MJPEG stream at `/api/detection/stream` for browsers and
other clients.

## Consequences

Simplest client and server code, works through any proxy, and is trivial to fake in
widget tests. Costs some bandwidth and caps the view at about 2 frames per second,
which is enough for monitoring. Switch the app to the MJPEG stream if smoother video
is needed.
