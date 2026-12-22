#!/bin/sh
# Keep release tools and the embedded framework on the same pinned version.
set -eu
cd "$(dirname "$0")"
name=Sparkle-2.11.0
archive=../build/$name.tar.xz
digest=34940e60a4f8a0b1c3bcbb8a6ecc15a0708b55d0b667e9a3bfc732df354bb89e
mkdir -p ../build
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
if [ ! -f "$archive" ]; then
  curl -fsSL --proto '=https' --proto-redir '=https' --retry 2 \
    "https://github.com/sparkle-project/Sparkle/releases/download/2.11.0/$name.tar.xz" \
    -o "$tmp/download"
  echo "$digest  $tmp/download" | shasum -a 256 -c - >&2
  mv "$tmp/download" "$archive"
fi
echo "$digest  $archive" | shasum -a 256 -c - >&2
tar --no-xattrs -xJf "$archive" -C "$tmp" Sparkle.framework bin LICENSE
codesign --verify --deep --strict "$tmp/Sparkle.framework"
# Synced folders may add Finder metadata to nested bundles after extraction.
dest="../build/$name"
mkdir -p "$dest/bin"
cp -RX "$tmp/Sparkle.framework" "$tmp/LICENSE" "$dest/"
# Replacing a signed executable in place can leave macOS with a stale signature
# for its inode. Install fresh files for the two tools used by release.sh.
for tool in generate_keys sign_update; do
  codesign --verify --strict "$tmp/bin/$tool"
  mv -f "$tmp/bin/$tool" "$dest/bin/$tool"
done
xattr -rd com.apple.FinderInfo "$dest/Sparkle.framework" 2>/dev/null || true
codesign --verify --deep --strict "$dest/Sparkle.framework"
