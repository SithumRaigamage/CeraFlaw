# 0008. develop/main branching with pull requests

- Status: Accepted
- Date: 2026-12-18

## Context

The project needs a stable released line and a place to integrate work.

## Decision

`main` holds released code; `develop` is the integration branch. Work happens on
`feature/`, `fix/`, `chore/` or `docs/` branches off `develop` and merges by pull
request with passing CI. A release is a pull request from `develop` into `main`
followed by a `vX.Y.Z` tag.

## Consequences

Clear separation of released and in-progress code. Requires branch protection on both
branches to enforce it.
