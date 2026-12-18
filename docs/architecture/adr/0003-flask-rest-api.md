# 0003. Flask REST API served by Waitress

- Status: Accepted
- Date: 2026-12-18

## Context

The prototype started Flask in a subprocess from the app. The rebuilt backend needs a
stable HTTP API that runs on macOS, Windows and Linux, streams JPEG frames and serves
a handful of JSON endpoints while a detection thread runs.

## Decision

Use Flask with an application factory (`create_app`) that accepts an injected worker
and database, served by Waitress with 8 threads. API routes live under `/api/`.
The two pre-1.0 routes (`/` and `/get_counts`) are kept for compatibility and
marked deprecated.

FastAPI was considered. Its async model and automatic OpenAPI are attractive, but
detection is CPU-bound in a thread anyway, the API is small, and Flask was already
in use. The OpenAPI spec is maintained by hand in `docs/api/openapi.yaml`.

## Consequences

Simple, synchronous code that is easy to test with Flask's test client. Waitress works
on Windows. The OpenAPI file must be updated by hand when routes change; the
`add-api-endpoint` Claude skill and the PR template remind contributors.
