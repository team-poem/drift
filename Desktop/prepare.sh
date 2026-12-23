#!/bin/sh
# The JSON parser is header-only. Keep the checked copy outside the source tree.
set -eu
cd "$(dirname "$0")"
sh sqlite_prepare.sh "${INCLUDE:-../build/include}"
sh update_prepare.sh "${INCLUDE:-../build/include}"
dest=${INCLUDE:-../build/include}/nlohmann
mkdir -p "$dest"
digest=9bea4c8066ef4a1c206b2be5a36302f8926f7fdc6087af5d20b417d0cf103ea6
check_header() { printf '%s  %s\n' "$digest" "$1" | sha256sum -c -; }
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
