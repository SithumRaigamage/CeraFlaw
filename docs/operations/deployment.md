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

## Option A: native install (recommended for USB cameras)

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
- History is in the `ceraflaw-data` volume.
- On Linux, pass a USB camera with `--device /dev/video0` and `CERAFLAW_CAMERA=0`.
  Docker Desktop on macOS and Windows cannot pass USB cameras.

## Backend on another machine

Set `CERAFLAW_HOST=0.0.0.0` on the backend, open the port in its firewall for the app
machine only, and enter `http://<backend-ip>:5000` in the app's Settings. The API has
no authentication, so only do this on a trusted, isolated network.

## Upgrading

1. Finish any running inspection.
2. Stop the backend and back up the database file.
3. Install the new release (new backend archive or `git pull`, then `pip install -r requirements.txt`; new desktop app).
4. Start the backend and check `/api/health` reports the new version.
5. Read `CHANGELOG.md` for anything that needs action.
