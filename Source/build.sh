#!/bin/sh
set -eu
cd "$(dirname "$0")"
stage=$(mktemp -d)
app="$stage/Drift.app/Contents"
mkdir -p "$app/MacOS" "$app/Resources"
cp Info.plist "$app/"
cp Drift.icns "$app/Resources/"
xcrun clang -arch arm64 -arch x86_64 -Os -Wall -fobjc-arc -mmacosx-version-min=13.0 -framework QuartzCore -framework ServiceManagement -framework Cocoa -framework IOKit Drift.m -o "$app/MacOS/Drift"
codesign --force --sign - "$stage/Drift.app"
ditto --noextattr "$stage/Drift.app" ../Drift.app
xattr -d com.apple.FinderInfo ../Drift.app 2>/dev/null || true
codesign --verify ../Drift.app
