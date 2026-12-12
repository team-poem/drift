#!/bin/sh
set -eu
cd "$(dirname "$0")"
stage=$(mktemp -d)
app="$stage/Drift.app/Contents"
mkdir -p "$app/MacOS" "$app/Resources"
cp Info.plist "$app/"
cp Drift.icns "$app/Resources/"
compile() {
  xcrun swiftc -module-cache-path "${TMPDIR:-/tmp}/DriftModules" -Osize -whole-module-optimization -target "$1-apple-macosx13.0" -import-objc-header Engine.h *.swift -framework ServiceManagement -framework IOKit -o "$stage/$1" ${flags:-}
}
if [ "${1:-}" = "--test" ]; then
  flags="-DDRIFT_TEST -Onone -g"
  compile "$(uname -m)"
  echo "$stage/$(uname -m)"
  exit
fi
compile arm64
compile x86_64
xcrun lipo -create "$stage/arm64" "$stage/x86_64" -output "$app/MacOS/Drift"
codesign --force --sign - "$stage/Drift.app"
ditto --noextattr "$stage/Drift.app" ../Drift.app
xattr -d com.apple.FinderInfo ../Drift.app 2>/dev/null || true
codesign --verify ../Drift.app
