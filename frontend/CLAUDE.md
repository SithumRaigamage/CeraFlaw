# Flutter app

Flutter stable (3.47+), Dart SDK >=3.5. Targets macOS, Windows, Linux today; iOS, Android and Web are being added. Check every UI change with `/check-adaptive-ui` (390x844 and 1400x1000).

## Structure

| Path | What it does |
|---|---|
| `lib/main.dart` | Shows `LaunchScreen`, loads `SettingsController`, then runs `CeraFlawApp`. |
| `lib/src/app.dart` | `MaterialApp`, light/dark themes from a seed colour, rebuilds `CeraFlawApi` when the backend URL changes. |
| `lib/src/app_scope.dart` | `AppScope` InheritedWidget: `api`, `settings`, `notes`. Get services with `AppScope.of(context)`. |
| `lib/src/api/ceraflaw_api.dart` | Typed REST client; 5 s timeout; throws `ApiException(message, statusCode)` with the backend's `error` text. |
| `lib/src/models/` | `DetectionStatus`, `DefectCounts`, `Inspection`, `AnalyticsSummary`, `SpotCheckResult`, `Thresholds`, `Note` with `fromJson`. |
| `lib/src/services/` | `SettingsController` (shared_preferences), `NotesRepository` (JSON in app support dir). |
| `lib/src/screens/` | One file per screen: app shell, dashboard, inspect hub, detection, history, more, thresholds, notes, settings, manual, batch, handoff, deleted items. |
| `lib/src/widgets/` | `BackendStatus`, `StateMessage`, `BrandMark` (app mark image), `LaunchScreen` (start-up splash, matches the native splash). |
| `assets/brand/ceraflaw_mark.png` | In-app mark. Generated with `ceraflaw_glyph.png`, all platform icons and the native splash images by `python3 tool/brand/generate_icons.py` (needs `rsvg-convert`); don't edit icon PNGs by hand. |
| `assets/manual.md` | In-app user manual (end-user facing; keep it in plain language). |

## Conventions

- Import `package:material_ui/material_ui.dart`, never `package:flutter/material.dart`.
- No state-management package: `StatefulWidget` per screen plus `AppScope`. Don't create `CeraFlawApi` or `http.Client` inside widgets.
- Check `mounted` after every `await` before using `context` or `setState`.
- Show backend errors to the user with `e.message` from `ApiException` (dialog for blocking actions, SnackBar otherwise).
- Use `ValueKey`s on inputs that tests target (for example `ValueKey('batch-id')`, `ValueKey('tile-60x60')`).
- Format with `dart format lib test`; `flutter analyze` must be clean (`flutter_lints`).

## Testing

- `flutter test`. Helpers in `test/helpers.dart`: `FakeBackend` (in-memory API on `MockClient`; records `calls`; set `online = false` to simulate an outage) and `pumpApp(tester, backend: ...)`.
- When the API changes, update `FakeBackend` to match, and `test/api_test.dart`.
- Every screen needs a test for its main path and its error/empty state.
- The Detecting screen polls on a 500 ms timer, so `pumpAndSettle` never settles while it is open. Advance it with `tester.pump(const Duration(milliseconds: 600))` (see `inspection_flow_test.dart`).
