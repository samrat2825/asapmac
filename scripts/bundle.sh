#!/bin/sh
# Builds ASAP.app into build/. Usage: scripts/bundle.sh [version]
set -e
cd "$(dirname "$0")/.."
VERSION=${1:-0.0.0}
swift build -c release
APP=build/ASAP.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp .build/release/ASAP "$APP/Contents/MacOS/"
mkdir -p "$APP/Contents/Frameworks" && cp -R .build/release/Sparkle.framework "$APP/Contents/Frameworks/"
mkdir -p "$APP/Contents/Resources" && cp Assets/AppIcon.icns Assets/icons/*.svg "$APP/Contents/Resources/"
# The packages' own resources (TelemetryDeck's privacy manifest).
for b in .build/release/*.bundle; do [ -d "$b" ] && cp -R "$b" "$APP/Contents/Resources/"; done
# Only the release workflow sets ASAP_RELEASE: other builds never update themselves.
sed "s/__VERSION__/$VERSION/g; s/__RELEASE__/${ASAP_RELEASE:-no}/" Info.plist > "$APP/Contents/Info.plist"
# Signs with $CODESIGN_IDENTITY, else the local "MacPad Dev" identity from scripts/dev-cert.sh, else ad-hoc.
# A stable identity keeps the Accessibility grant across rebuilds; ad-hoc loses it every build.
if [ -z "$CODESIGN_IDENTITY" ] && security find-identity -v -p codesigning 2>/dev/null | grep -q "MacPad Dev"; then CODESIGN_IDENTITY="MacPad Dev"; fi
# Inside out: Sparkle's helpers, then the framework, then the app.
SPARKLE="$APP/Contents/Frameworks/Sparkle.framework/Versions/B"
for part in "$SPARKLE/XPCServices/Installer.xpc" "$SPARKLE/XPCServices/Downloader.xpc" "$SPARKLE/Autoupdate" "$SPARKLE/Updater.app" "$APP/Contents/Frameworks/Sparkle.framework" "$APP"; do
  codesign --force --sign "${CODESIGN_IDENTITY:--}" --preserve-metadata=entitlements "$part"
done
echo "Signed as: ${CODESIGN_IDENTITY:-ad-hoc}"
echo "Built $APP ($VERSION)"
