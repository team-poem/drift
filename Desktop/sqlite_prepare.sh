#!/bin/sh
# Build SQLite into both binaries so updates need no new runtime libraries.
set -eu
dest=$1
mkdir -p "$dest"
archive="$dest/sqlite-amalgamation-3510300.zip"
if [ ! -f "$archive" ]; then
    temp=$(mktemp "$dest/.sqlite.XXXXXXXX")
    trap 'rm -f "$temp"' EXIT
    curl -fsSL --proto '=https' --proto-redir '=https' --retry 2 \
        https://www.sqlite.org/2026/sqlite-amalgamation-3510300.zip -o "$temp"
else
    temp=$archive
fi
printf '%s  %s\n' acb1e6f5d832484bf6d32b681e858c38add8b2acdfd42ac5df24b8afb46552b4 "$temp" | sha256sum -c -
python3 - "$temp" "$dest" <<'PY'
from pathlib import Path
import sys, zipfile
with zipfile.ZipFile(sys.argv[1]) as archive:
    for name in ('sqlite3.c', 'sqlite3.h'):
        data = archive.read('sqlite-amalgamation-3510300/' + name)
        out = Path(sys.argv[2]) / name
        if not out.exists() or out.read_bytes() != data:
            out.write_bytes(data)
PY
if [ "$temp" != "$archive" ]; then mv "$temp" "$archive"; fi
