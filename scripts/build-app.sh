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
  profile=build/profile.plist
  entitlements=build/Gamepad.entitlements
  security cms -D -i "$PROVISIONING_PROFILE" -o "$profile"
  if ! /usr/libexec/PlistBuddy -c "Print :Entitlements:com.apple.developer.hid.virtual.device" "$profile" >/dev/null; then
    echo "The profile doesn't include the HID Virtual Device capability." >&2
    exit 1
  fi
  cp Resources/Gamepad.entitlements "$entitlements"
  # macOS matches an app to its profile by these identifiers.
  for key in com.apple.application-identifier com.apple.developer.team-identifier; do
    value=$(/usr/libexec/PlistBuddy -c "Print :Entitlements:$key" "$profile")
    /usr/libexec/PlistBuddy -c "Add :$key string $value" "$entitlements"
  done
  sign+=(--entitlements "$entitlements")
fi
codesign "${sign[@]}" "$app"
codesign --verify --strict "$app"
echo "Built $app"
