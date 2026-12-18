# Release process

CeraFlaw uses [Semantic Versioning](https://semver.org/): `MAJOR.MINOR.PATCH`.
Breaking API or data changes bump MAJOR, new features bump MINOR, fixes bump PATCH.

## Version numbers live in three places

| File | Field |
|---|---|
| `backend/ceraflaw/__init__.py` | `__version__` (shown by `/api/health`) |
| `frontend/pubspec.yaml` | `version: X.Y.Z+BUILD` (increase BUILD every release) |
| `CHANGELOG.md` | `## [X.Y.Z]` heading |

## Steps

1. On a branch off `develop` (for example `chore/release-1.1.0`):
   - Move the `[Unreleased]` entries in `CHANGELOG.md` under a new `## [X.Y.Z]` heading.
   - Bump the version in the two code files above.
   - Open a PR into `develop` and merge it when CI is green.
2. Run the [manual release checklist](../testing/strategy.md#manual-release-checklist).
3. Open a PR from `develop` into `main` titled `Release vX.Y.Z`, and merge it.
4. Tag `main`:

   ```bash
   git checkout main && git pull
   git tag vX.Y.Z && git push origin vX.Y.Z
   ```

5. The `Release` workflow builds the macOS, Windows and Linux apps and a backend archive,
   and publishes a GitHub release with the changelog section as notes. Check the release
   page once it finishes and download one build to smoke test.

## Hotfixes

Branch `fix/<name>` off `main`, fix, bump PATCH, PR into `main`, tag, then merge `main`
back into `develop`.

The `release` Claude skill automates steps 1, 3 and 4 with confirmation at each step.
