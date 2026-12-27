#!/bin/sh
# Regenerates docs/*.png and docs/demo.gif from the app's own views. Needs ffmpeg for the GIF.
set -e
cd "$(dirname "$0")/.."
mkdir -p build docs
cp scripts/mockups.swift build/mockups_main.swift
rm -f build/mockups
swiftc -O Sources/ASAP/Config.swift Sources/ASAP/HoldKey.swift Sources/ASAP/Layout.swift Sources/ASAP/Shapes.swift Sources/ASAP/Overlay.swift Sources/ASAP/Mirror.swift Sources/ASAP/NotchPanel.swift Sources/ASAP/Countdown.swift Sources/ASAP/Runner.swift Sources/ASAP/MascotArt.swift Sources/ASAP/Mascot.swift Sources/ASAP/Breathing.swift Sources/ASAP/Favorites.swift Sources/ASAP/Tasks.swift Sources/ASAP/Cards.swift Sources/ASAP/PresenterNotes.swift Sources/ASAP/ScreenDraw.swift build/mockups_main.swift -o build/mockups 2>&1 | grep -v "xcrun\|PlatformPath" || true
test -x build/mockups || { echo "mockups.swift failed to compile"; exit 1; }
build/mockups
ffmpeg -v error -y -framerate 12 -i build/gif/f%03d.png -vf "split[a][b];[a]palettegen=max_colors=128[p];[b][p]paletteuse=dither=bayer" docs/demo.gif
echo "docs/demo.gif"
