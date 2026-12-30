#!/bin/sh
set -eu
cd "$(dirname "$0")"
sh sparkle.sh >&2
sh ../Desktop/json_prepare.sh >&2
sparkle="$(pwd)/../build/Sparkle-2.11.0"
rpath='@executable_path/../Frameworks'
stage=$(mktemp -d)
app="$stage/Drift.app/Contents"
mkdir -p "$app/MacOS" "$app/Resources"
cp Info.plist "$app/"
cp Drift.icns "$app/Resources/"
cp -R AIIcons "$app/Resources/"
cp ../LICENSE "$app/Resources/Drift-LICENSE.txt"
cp ../NOTICE "$app/Resources/Drift-NOTICE.txt"
cp ../Desktop/JSON-LICENSE.txt "$app/Resources/"
compile() {
  xcrun clang++ -std=c++17 -Os -target "$1-apple-macosx13.0" -I../build/include -c ../Desktop/claude_status.cpp -o "$stage/status-$1.o"
  xcrun clang++ -std=c++17 -Os -target "$1-apple-macosx13.0" -I../build/include -c ../Desktop/git_activity.cpp -o "$stage/git-$1.o"
  xcrun swiftc -module-cache-path "${TMPDIR:-/tmp}/DriftModules" -Osize -whole-module-optimization -target "$1-apple-macosx13.0" -import-objc-header Engine.h *.swift "$stage/status-$1.o" "$stage/git-$1.o" -lc++ -F "$sparkle" -framework Sparkle -Xlinker -rpath -Xlinker "$rpath" -framework ServiceManagement -framework IOKit -lsqlite3 -o "$stage/$1" ${flags:-}
}
if [ "${1:-}" = "--test" ]; then
  rpath="$sparkle"
  flags="-DDRIFT_TEST -Onone -g"
  compile "$(uname -m)"
  cp -R AIIcons "$stage/"
  echo "$stage/$(uname -m)"
  exit
fi
compile arm64
compile x86_64
xcrun lipo -create "$stage/arm64" "$stage/x86_64" -output "$app/MacOS/Drift"
mkdir -p "$app/Frameworks"
cp -RX "$sparkle/Sparkle.framework" "$app/Frameworks/"
cp "$sparkle/LICENSE" "$app/Resources/Sparkle-LICENSE.txt"
codesign --force --sign - "$stage/Drift.app"
ditto --noextattr "$stage/Drift.app" ../Drift.app
xattr -rd com.apple.FinderInfo ../Drift.app 2>/dev/null || true
codesign --verify --deep --strict ../Drift.app
