#!/bin/bash
# Builds a signed version for GitHub to publish, as build/release/JoyBridge.zip
# and the appcast.xml that tells installed copies about it.
#
# RELEASE_KIT    base64 of a .tar.gz with key.pem (the signing key),
#                JoyBridge.provisionprofile (it holds the certificate) and
#                sparkle.key (signs updates)
# RELEASE_BUILD  build number, higher than the last one
set -euo pipefail
cd "$(dirname "$0")/.."

kit=$(mktemp -d)
keychain=$kit/release.keychain-db
trap 'security delete-keychain "$keychain" 2>/dev/null || true; rm -rf "$kit"' EXIT
base64 -d <<<"$RELEASE_KIT" | tar -xz -C "$kit"
unset RELEASE_KIT

export PROVISIONING_PROFILE=$kit/JoyBridge.provisionprofile
security cms -D -i "$PROVISIONING_PROFILE" -o "$kit/profile.plist"
plutil -extract DeveloperCertificates.0 raw -o - "$kit/profile.plist" | base64 -d >"$kit/certificate.cer"
certificate() { openssl x509 -inform der -in "$kit/certificate.cer" -noout "$@"; }

# macOS trusts the certificate only together with the Apple one that issued it.
issuer=$(certificate -issuer | sed -n 's/.*OU *= *\(G[0-9]*\).*/\1/p')
curl -fsSo "$kit/apple.cer" "https://www.apple.com/certificateauthority/AppleWWDRCA$issuer.cer"

security create-keychain -p "" "$keychain"
security set-keychain-settings "$keychain"
security unlock-keychain -p "" "$keychain"
for item in key.pem certificate.cer apple.cer; do
  security import "$kit/$item" -k "$keychain" -T /usr/bin/codesign >/dev/null
done
security set-key-partition-list -S apple-tool:,apple: -s -k "" "$keychain" >/dev/null
# codesign only looks in keychains on this list.
security list-keychains -d user -s "$keychain" login.keychain-db

SIGN_IDENTITY=$(certificate -fingerprint -sha1 | sed 's/.*=//;s/://g') ./scripts/build-app.sh

out=build/release
rm -rf "$out" && mkdir -p "$out"
ditto -c -k --keepParent build/JoyBridge.app "$out/JoyBridge.zip"
signature=$(.build/artifacts/sparkle/Sparkle/bin/sign_update --ed-key-file "$kit/sparkle.key" "$out/JoyBridge.zip")
version=0.1.$RELEASE_BUILD
cat >"$out/appcast.xml" <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>JoyBridge</title>
    <item>
      <title>$version</title>
      <pubDate>$(date -u "+%a, %d %b %Y %H:%M:%S +0000")</pubDate>
      <sparkle:version>$RELEASE_BUILD</sparkle:version>
      <sparkle:shortVersionString>$version</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>15.0</sparkle:minimumSystemVersion>
      <enclosure url="${DOWNLOADS:-https://github.com/mikejmckinney/joycon2-mac/releases/download}/v$version/JoyBridge.zip" type="application/octet-stream" $signature/>
    </item>
  </channel>
</rss>
XML
echo "Built version $version"
