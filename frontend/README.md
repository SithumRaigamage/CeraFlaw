# CeraFlaw desktop app

Flutter desktop app (macOS, Windows, Linux) for running inspections and reviewing production history. It talks to the backend over HTTP; see the root README for the full setup.

```bash
flutter pub get
flutter run -d macos     # or windows / linux
flutter analyze
flutter test
```

The backend address defaults to `http://127.0.0.1:5000` and can be changed in **Settings**.

## Layout

```text
lib/
  main.dart                 entry point, loads settings
  src/app.dart              MaterialApp, themes, service wiring
  src/app_scope.dart        gives screens access to the API, settings and notes
  src/api/                  typed client for the backend REST API
  src/models/               DetectionStatus, Inspection, Note
  src/services/             settings (shared_preferences), notes storage
  src/screens/              one file per screen
  src/widgets/              shared widgets
assets/manual.md            in-app user manual
```
