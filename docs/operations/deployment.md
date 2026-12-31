# Deployment

A CeraFlaw station is one computer next to the line with a camera, running the backend
and the desktop app. The backend can also run on a separate machine.

## Hardware

| Part | Minimum | Recommended |
|---|---|---|
| CPU | 4 cores, 2018 or newer | 8 cores, or an NVIDIA GPU with CUDA for larger models |
| RAM | 8 GB | 16 GB |
| Disk | 5 GB free (Python, PyTorch, models) | SSD |
| Camera | 720p USB webcam | 1080p industrial USB3 or GigE/RTSP camera with fixed focus and exposure |
| Lighting | Even room light | Diffuse LED panel over the conveyor, no direct glare |

## Desktop app only (simplest)

1. Download the app for your system from the GitHub release, unpack it and open it. The
   macOS build needs Apple silicon. The builds are not signed yet, so the first launch
   needs right-click, **Open** on macOS, or **More info**, **Run anyway** on Windows.
2. Wait for the home screen. The first start can take a minute.
3. Allow the camera when macOS asks.

The app starts its own backend and stops it on quit. It does not start by itself after a
power cut; use Option A for a station that must.

Data, `backend.log` and optional settings are in the `station` folder:

| System | Folder |
|---|---|
| macOS | `~/Library/Containers/<app id>/Data/Library/Application Support/<app id>/station` |
| Windows | `station` inside CeraFlaw's folder in `%APPDATA%` |
| Linux | `station` inside CeraFlaw's folder in `~/.local/share` |

To change a setting such as the camera, create `station.env` there with one
`CERAFLAW_NAME=value` per line (see [configuration](configuration.md)) and reopen the app:

```ini
CERAFLAW_CAMERA=1
```

To let phones connect, also set `CERAFLAW_HOST=0.0.0.0`, a fixed `CERAFLAW_PORT` and a long
`CERAFLAW_API_KEY`, and enter the same key in the app's Settings.

If you already run a backend on this computer, the app uses that one. Its history is not
copied into the bundled backend.

## Option A: separate backend (starts after a power cut)

1. Install Python 3.11+ and Git.
2. Get the code: download the `CeraFlaw-vX.Y.Z-backend.tar.gz` release asset, or clone the repository.
3. Install and run:

   ```bash
   cd backend
   python -m venv .venv
   source .venv/bin/activate            # Windows: .venv\Scripts\activate
   pip install -r requirements.txt
   python -m ceraflaw
   ```

4. Download the desktop app for your OS from the GitHub release and open it. On macOS,
   the first launch of an unsigned app needs right-click, **Open**.
5. Check the home screen shows **Backend connected**.

### Start the backend automatically

- **Linux (systemd)**: create `/etc/systemd/system/ceraflaw.service`:

  ```ini
  [Unit]
  Description=CeraFlaw backend
  After=network.target

  [Service]
  WorkingDirectory=/opt/ceraflaw/backend
  ExecStart=/opt/ceraflaw/backend/.venv/bin/python -m ceraflaw
  Environment=CERAFLAW_CAMERA=0
  Restart=on-failure
  User=ceraflaw

  [Install]
  WantedBy=multi-user.target
  ```

  then `sudo systemctl enable --now ceraflaw`.
- **macOS**: a LaunchAgent plist running the same command, or start it from a login script.
- **Windows**: Task Scheduler "At log on" task running `.venv\Scripts\python.exe -m ceraflaw` in the backend folder.

## Option B: Docker (network cameras or video files)

```bash
docker build -t ceraflaw-backend backend
docker run -d --name ceraflaw --restart unless-stopped \
  -p 127.0.0.1:5000:5000 -v ceraflaw-data:/data \
  -e CERAFLAW_CAMERA=rtsp://camera.local/stream ceraflaw-backend
```

- The image uses CPU PyTorch and has a health check on `/api/health`.
- The container binds `0.0.0.0` internally even when only `127.0.0.1` is published, so
  the Host check above still applies; set `CERAFLAW_API_KEY` too if other machines or
  browsers on the host are not trusted.
- History is in the `ceraflaw-data` volume.
- On Linux, pass a USB camera with `--device /dev/video0` and `CERAFLAW_CAMERA=0`.
  Docker Desktop on macOS and Windows cannot pass USB cameras.

## Backend on another machine

Set `CERAFLAW_HOST=0.0.0.0` on the backend, open the port in its firewall for the app
machine only, and enter `http://<backend-ip>:5000` in the app's Settings. Set
`CERAFLAW_API_KEY` (and enter it in the app), plus `CERAFLAW_CORS_ORIGINS` if a web build
is served from another machine, and only do this on a trusted, isolated network: there
is no TLS yet (CF-2201).

The backend answers `403 Host not allowed` to requests whose `Host` header is a name
other than `localhost` or an IP address (a DNS-rebinding guard, on every bind). Phones
using `http://<backend-ip>:5000` are fine; to reach the station by a name such as
`http://inspection-pc.local:5000`, add it to `CERAFLAW_ALLOWED_HOSTS`.

## Backup and restore

The backend backs up the database and evidence images every night at
`CERAFLAW_BACKUP_TIME` (default 02:00 station time) and keeps 30 days
(`CERAFLAW_BACKUP_RETENTION_DAYS`). If the station was off at that time, it backs up as
soon as it starts. Each backup is one zip, `ceraflaw-backup-<UTC time>.zip`, with the
database, the images and a manifest of SHA-256 checksums.

**Keep a copy off the station.** By default backups sit in `data/backups/`, on the same
disk as the database. Set `CERAFLAW_BACKUP_DIR` to a second disk or a mounted network
share, or copy backups off regularly (`GET /api/backups/{name}` downloads one).

Check backups: `GET /api/backups` shows the newest, the next run and `last_error`;
`POST /api/backups/{name}/verify` (or `python -m ceraflaw.backup verify NAME`) checks
the checksums and runs SQLite's integrity check.

To restore (run from `backend/`, with the same `CERAFLAW_*` settings as the service):

1. Stop the backend (and the app), so nothing writes to the database.
2. `python -m ceraflaw.backup verify ceraflaw-backup-20261220T020000Z.zip`
3. `python -m ceraflaw.backup restore ceraflaw-backup-20261220T020000Z.zip --yes`.
   It checks the backup again, renames the current database and image folder to
   `*.pre-restore-<time>` (nothing is deleted), unpacks the backup and points evidence
   images at this machine's image folder.
4. Start the backend. `GET /api/history` should show the restored records. Runs that
   were running when the backup was taken show as `INCOMPLETE` (rule V12).
5. When everything looks right, delete the `*.pre-restore-*` files. To undo the restore,
   stop the backend and rename them back.

Test a restore on a spare machine or folder at every release (set `CERAFLAW_DB_PATH`
to a scratch path first).

## Upgrading

1. Finish any running inspection.
2. Make a backup (`POST /api/backups` or `python -m ceraflaw.backup create`), then
   stop the backend.
3. Install the new release (new backend archive or `git pull`, then `pip install -r requirements.txt`; new desktop app).
4. Start the backend and check `/api/health` reports the new version.
5. Read `CHANGELOG.md` for anything that needs action.
