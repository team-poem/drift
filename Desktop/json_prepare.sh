#!/bin/sh
# The same pinned JSON parser builds the status line integration on all platforms.
set -eu
cd "$(dirname "$0")"
dest=${1:-../build/include}/nlohmann

mkdir -p "$dest"
digest=9bea4c8066ef4a1c206b2be5a36302f8926f7fdc6087af5d20b417d0cf103ea6
check_header() {
    if command -v sha256sum >/dev/null 2>&1; then
        printf '%s  %s\n' "$digest" "$1" | sha256sum -c -
    else
        printf '%s  %s\n' "$digest" "$1" | shasum -a 256 -c -
    fi
}
if [ -f "$dest/json.hpp" ]; then
    check_header "$dest/json.hpp"
    exit
fi
file=$(mktemp "$dest/.json.XXXXXXXX")
trap 'rm -f "$file"' EXIT
trap 'exit 1' HUP INT TERM
curl -fsSL --proto '=https' --proto-redir '=https' --retry 2 \
    https://raw.githubusercontent.com/nlohmann/json/v3.11.3/single_include/nlohmann/json.hpp \
    -o "$file"
check_header "$file"
mv "$file" "$dest/json.hpp"
