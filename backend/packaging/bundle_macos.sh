#!/usr/bin/env bash
# Put the bundled backend inside the macOS app and sign the result.
# Usage: bundle_macos.sh <ceraflaw.app> <ceraflaw-backend folder> [signing identity]
set -euo pipefail
app=$1 backend=$2 identity=${3:--}
entitlements="$(cd "$(dirname "$0")/../.." && pwd)/frontend/macos/Runner/Release.entitlements"

rm -rf "$app/Contents/Resources/backend"
ditto "$backend" "$app/Contents/Resources/backend"
# Adding files breaks the seal Xcode made. The backend's own binaries keep their
# signatures; it inherits the app's sandbox when the app starts it.
codesign --force --sign "$identity" --entitlements "$entitlements" "$app"
codesign --verify --strict "$app"
