# 0005. Flutter for the desktop app

- Status: Accepted
- Date: 2026-12-18

## Context

Inspection PCs may run Windows, macOS or Linux. The original prototype was already a
Flutter app.

## Decision

Keep Flutter for a native desktop app on all three platforms, using
`package:material_ui` for Material widgets and an `InheritedWidget` (`AppScope`) for
dependency injection instead of a state management package.

## Consequences

One codebase and one test suite for three platforms. No extra state management
dependency; screens are simple enough not to need one. If state grows (offline queue,
multi-camera), revisit with Riverpod or Bloc in a new ADR.
