#!/bin/bash
# Builds build/JoyBridge.app.
#
# SIGN_IDENTITY          code signing identity. Without one the app is signed
#                        for this Mac only, and macOS asks for the
#                        Accessibility permission again after each rebuild.
# PROVISIONING_PROFILE   profile that includes the HID Virtual Device
#                        capability. Turns the gamepad output on.
# RELEASE_BUILD          build number of a version for GitHub Releases. Only
#                        those builds update themselves.
set -euo pipefail
cd "$(dirname "$0")/.."

app=build/JoyBridge.app
sign=(codesign --force --sign "${SIGN_IDENTITY:--}")

swift build -c release --product JoyBridge
products=$(swift build -c release --show-bin-path)
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Frameworks" "$app/Contents/Resources"
cp "$products/JoyBridge" "$app/Contents/MacOS/"
cp Resources/Info.plist "$app/Contents/"
cp Resources/AppIcon.icns "$app/Contents/Resources/"
# Both licenses ask to be passed on with every copy.
cp LICENSE "$app/Contents/Resources/JoyBridge-LICENSE.txt"
cp .build/checkouts/Sparkle/LICENSE "$app/Contents/Resources/Sparkle-LICENSE.txt"
if [[ -n "${RELEASE_BUILD:-}" ]]; then
  feed=${UPDATE_FEED:-https://github.com/mikejmckinney/joybridge/releases/latest/download/appcast.xml}
  /usr/libexec/PlistBuddy -c "Set :CFBundleVersion $RELEASE_BUILD" \
    -c "Set :CFBundleShortVersionString 0.1.$RELEASE_BUILD" \
    -c "Add :SUFeedURL string $feed" "$app/Contents/Info.plist"
fi

sparkle=$app/Contents/Frameworks/Sparkle.framework
ditto "$products/Sparkle.framework" "$sparkle"
# Only sandboxed apps need these.
rm -rf "$sparkle/XPCServices" "$sparkle/Versions/B/XPCServices"
"${sign[@]}" "$sparkle/Versions/B/Autoupdate" "$sparkle/Versions/B/Updater.app"
"${sign[@]}" "$sparkle"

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
"${sign[@]}" "$app"
codesign --verify --strict --deep "$app"
echo "Built $app"
