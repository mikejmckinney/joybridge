#!/bin/bash
# Builds build/JoyBridge.app.
#
# SIGN_IDENTITY          code signing identity. Without one the app is signed
#                        for this Mac only, and macOS asks for the
#                        Accessibility permission again after each rebuild.
# PROVISIONING_PROFILE   profile that includes the HID Virtual Device
#                        capability. Turns the gamepad output on.
set -euo pipefail
cd "$(dirname "$0")/.."

app=build/JoyBridge.app
sign=(--force --sign "${SIGN_IDENTITY:--}")

swift build -c release --product JoyBridge
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp "$(swift build -c release --show-bin-path)/JoyBridge" "$app/Contents/MacOS/"
cp Resources/Info.plist "$app/Contents/"
if [[ -n "${PROVISIONING_PROFILE:-}" ]]; then
  cp "$PROVISIONING_PROFILE" "$app/Contents/embedded.provisionprofile"
  sign+=(--entitlements Resources/Gamepad.entitlements)
fi
codesign "${sign[@]}" "$app"
codesign --verify --strict "$app"
echo "Built $app"
