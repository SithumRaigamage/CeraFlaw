#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BACKEND_DIR="$ROOT_DIR/backend"
FRONTEND_DIR="$ROOT_DIR/frontend"
VENV_PYTHON="$ROOT_DIR/.venv/bin/python"

if [[ ! -x "$VENV_PYTHON" ]]; then
  echo "Creating Python virtual environment at $ROOT_DIR/.venv..."
  python3 -m venv "$ROOT_DIR/.venv"
  "$ROOT_DIR/.venv/bin/pip" install -r "$BACKEND_DIR/requirements.txt" -r "$BACKEND_DIR/requirements-dev.txt"
fi

TARGET="${1:-macos}"
CAMERA_SRC="${CERAFLAW_CAMERA:-tests/data/sample.mp4}"
PORT="${CERAFLAW_PORT:-5000}"

echo "Starting CeraFlaw backend on port $PORT (camera: $CAMERA_SRC)..."
(
  cd "$BACKEND_DIR"
  CERAFLAW_CAMERA="$CAMERA_SRC" CERAFLAW_PORT="$PORT" CERAFLAW_HOST="0.0.0.0" "$VENV_PYTHON" -m ceraflaw
) &
BACKEND_PID=$!

cleanup() {
  echo "Stopping backend (PID $BACKEND_PID)..."
  kill "$BACKEND_PID" 2>/dev/null || true
}
trap cleanup EXIT

echo "Waiting for backend health check..."
for _ in $(seq 1 30); do
  if curl -fsS "http://127.0.0.1:$PORT/api/health" >/dev/null 2>&1; then
    echo "Backend is healthy!"
    break
  fi
  sleep 0.5
done

echo "Launching CeraFlaw Flutter app on '$TARGET'..."
cd "$FRONTEND_DIR"
flutter run -d "$TARGET"
