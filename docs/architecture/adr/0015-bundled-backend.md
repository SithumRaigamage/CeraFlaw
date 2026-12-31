# 0015. Bundle the backend inside the desktop app

- Status: Accepted
- Date: 2026-12-31

## Context

The desktop release needed a separate Python install and a terminal to start the backend
(CF-1007, audit finding G6), which a plant cannot be asked to do. The backend needs
PyTorch and OpenCV, must release the camera when the app closes, and must not disturb
stations that already run it as a service. Port 5000, its default, is often taken: on
macOS, AirPlay listens there.

## Decision

- **PyInstaller folder build.** Each desktop release contains the backend with its own
  Python, libraries and models (`backend/packaging/`).
- **The app owns the process.** `LocalBackend` starts `ceraflaw-backend --managed DIR`.
  The backend picks a free port and reports its address as a JSON line on stdout.
- **Stdin is the lifeline.** The app holds the backend's stdin open. The OS closes it when
  the app quits or crashes, and the backend then stops. This needs no process IDs and works
  the same on all three systems.
- **Existing stations win.** The bundled backend starts only while the backend address is
  the default and no CeraFlaw backend answers there.
- **One backend per data folder.** An OS file lock refuses a second copy, because two
  would mark each other's running inspections incomplete.
- **Quitting during a run makes it INCOMPLETE.** The counts are saved, but nobody confirmed
  the run was finished (rule V12).
- **The macOS sandbox stays on.** The backend inherits it, so the app now also needs the
  camera and listening-socket entitlements.

## Consequences

- Easier: install one program and open it. No Python, terminal or port settings.
- Harder: downloads grow by several hundred megabytes, mostly PyTorch.
- Harder: the first start after installing can take up to a minute while the system scans
  the new files. The app shows a message during it.
- The bundled backend listens on this computer only. For phones, set
  `CERAFLAW_HOST`, `CERAFLAW_PORT` and `CERAFLAW_API_KEY` in `station.env`.
- macOS builds run on Apple silicon only, because the backend is built for that processor.
- Not covered: starting by itself after a power cut (CF-2105), installers, and code
  signing. Until builds are signed, macOS and Windows warn on the first launch.
