# Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| App shows **Backend offline** | Backend not running, wrong address, or firewall | Start `python -m ceraflaw`; check `curl http://127.0.0.1:5000/api/health`; check the address in Settings matches host and port. |
| "Could not start detection: ..." on Start | Model file missing or unreadable | Check `CERAFLAW_MODEL_PATH`; the default is `backend/models/model_n.pt`. If the file is a few hundred bytes it is a Git LFS pointer: run `git lfs pull`. |
| Detecting screen says "Could not open camera/video source 0" | No camera at that index, camera in use by another app, or no camera permission | Close other camera apps; try `CERAFLAW_CAMERA=1`; on macOS allow camera access for Terminal (or the app running Python) in System Settings, Privacy & Security, Camera. |
| "Detection is already running" (409) | A previous run was not finished, for example the app was closed mid-run | Call `curl -X POST http://127.0.0.1:5000/api/detection/stop` or restart the backend. |
| "Waiting for camera..." never changes | First start is loading the model, or the source gives no frames | Wait 10 to 20 seconds on first start; check backend logs; test the source with `CERAFLAW_CAMERA=tests/data/sample.mp4`. |
| "Video source ended." immediately | Video file path wrong or stream dropped | Check the path is relative to where you start the backend, or use an absolute path; check the stream URL in VLC. |
| Counts stay at zero although defects are visible | Defects never cross the counting line band, confidence too high, or wrong model/classes | Watch where the red line is; adjust `CERAFLAW_LINE_X` / `CERAFLAW_LINE_OFFSET`; lower `CERAFLAW_CONFIDENCE`; check `classes.txt` order matches the model. A 2-class model never counts line/crack. |
| Same defect counted several times | Low frame rate relative to conveyor speed | Use `model_n.pt`, a faster machine or a GPU, or slow the conveyor. |
| Live view is jerky | Expected: the app polls about twice a second | Open `http://127.0.0.1:5000/api/detection/stream` in a browser for smoother video. |
| High CPU use | YOLO runs on every frame | Use the `n` model; lower camera resolution; a GPU build of PyTorch. |
| `ImportError: libGL.so.1` (Linux) | OpenCV system libraries missing | `sudo apt-get install -y libgl1 libglib2.0-0` |
| History empty after moving the backend | Different `CERAFLAW_DB_PATH` or working copy | Point `CERAFLAW_DB_PATH` at the old file. |
| macOS: "app is damaged or can't be opened" | Unsigned build quarantined by Gatekeeper | Right-click the app, Open; or `xattr -dr com.apple.quarantine CeraFlaw.app`. |

## Logs

The backend logs to the terminal. Use `CERAFLAW_LOG_LEVEL=DEBUG` for more detail. In
Docker: `docker logs ceraflaw`. Under systemd: `journalctl -u ceraflaw -f`.

## Reporting a bug

Open a GitHub issue with the bug report template. Include the backend version
(`/api/health`), OS, the backend log around the problem, and steps to reproduce.
