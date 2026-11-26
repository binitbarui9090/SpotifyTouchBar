#!/bin/bash
# SpotifyTouchBar.app build karta hai -> build/SpotifyTouchBar.app
set -e
cd "$(dirname "$0")"
APP="build/SpotifyTouchBar.app"
rm -rf build
mkdir -p "$APP/Contents/MacOS"
swiftc -O SpotifyTouchBar.swift -framework AppKit -o "$APP/Contents/MacOS/SpotifyTouchBar"
cp Info.plist "$APP/Contents/Info.plist"
mkdir -p "$APP/Contents/Resources"
cp icon.png "$APP/Contents/Resources/icon.png"
codesign --force --sign - "$APP"
echo "✅ Ban gaya: $APP"
echo "Chalane ke liye:  open \"$APP\""
