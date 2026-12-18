# 0002. Backend and app in one repository

- Status: Accepted
- Date: 2026-12-18

## Context

The backend and the desktop app share one API contract and are released together.

## Decision

Keep both in one repository: `backend/` and `frontend/`, with path-filtered CI
workflows so each side only runs its own checks.

## Consequences

An API change and its client change land in one pull request. Releases build both
from one tag. Contributors need both toolchains only if they touch both sides.
