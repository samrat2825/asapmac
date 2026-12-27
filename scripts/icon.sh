#!/bin/sh
# Regenerates Assets/AppIcon.icns from docs/icon.svg.
set -e
cd "$(dirname "$0")/.."
mkdir -p build
swift scripts/icon.swift
iconutil -c icns build/AppIcon.iconset -o Assets/AppIcon.icns
