#!/bin/sh
# Wraps build/ASAP.app in a DMG with an Applications shortcut. Usage: scripts/dmg.sh [version]
set -e
cd "$(dirname "$0")/.."
VERSION=${1:-0.0.0}
STAGE=build/dmg
rm -rf "$STAGE" && mkdir -p "$STAGE"
cp -R build/ASAP.app "$STAGE/"
ln -s /Applications "$STAGE/Applications"
rm -f "build/ASAP-$VERSION.dmg"
hdiutil create -volname "ASAP" -srcfolder "$STAGE" -fs HFS+ -ov -format UDZO "build/ASAP-$VERSION.dmg" >/dev/null 2>&1 || hdiutil create -volname "ASAP" -srcfolder "$STAGE" -fs HFS+ -ov -format UDZO "build/ASAP-$VERSION.dmg" >/dev/null
rm -rf "$STAGE"
echo "Built build/ASAP-$VERSION.dmg"
