---
name: release
description: Prepare and cut a CeraFlaw release - changelog, version bumps, develop to main PR and vX.Y.Z tag. Use when the user asks to release, ship, tag or bump the version.
disable-model-invocation: true
---

# Cut a release

Follow `docs/operations/release-process.md`. Confirm with the user before every step
that pushes, opens a PR, merges or tags.

1. **Pick the version** (SemVer) from `CHANGELOG.md` `[Unreleased]`: breaking API/data change → major, new feature → minor, fixes only → patch. Tell the user your choice and why.
2. **Prepare on a branch** `chore/release-X.Y.Z` off an up-to-date `develop`:
   - `CHANGELOG.md`: move `[Unreleased]` items under `## [X.Y.Z]`; leave an empty `## [Unreleased]`.
   - `backend/ceraflaw/__init__.py`: `__version__ = "X.Y.Z"`.
   - `frontend/pubspec.yaml`: `version: X.Y.Z+<previous build + 1>`.
   - Run backend and frontend checks.
   - Commit `chore(release): X.Y.Z`, push, open a PR into `develop`.
3. After it merges, remind the user to run the manual checklist in `docs/testing/strategy.md`.
4. Open a PR `develop` → `main` titled `Release vX.Y.Z` with the changelog section as the body.
5. After it merges, tag: `git checkout main && git pull && git tag vX.Y.Z && git push origin vX.Y.Z`.
6. Watch the `Release` workflow; when done, link the GitHub release and list its assets (macOS, Windows, Linux, backend).
