#!/bin/sh
set -eu
export LC_ALL=C

fail() { printf '%s\n' "$*" >&2; exit 1; }
[ "$#" -le 1 ] || fail "Usage: sh Source/release.sh [new-output-directory]"
root=$(CDPATH= cd "$(dirname "$0")/.." && pwd -P)
tools="$root/build/Sparkle-2.11.0/bin"
bundle=com.team-poem.drift
account=com.team-poem.drift.release
releases=https://github.com/team-poem/drift/releases

value() { plutil -extract "$1" raw -expect "${2:-string}" -o - "$plist"; }
require() {
  [ "$(value "$1" "${3:-string}")" = "$2" ] || fail "Drift.app needs $1 set to $2."
}
version_number() {
  number=$(value "$1") || fail "Missing $1 in Drift.app."
  case "$number" in
    ''|*[!0-9.]*|.*|*.|*..*) fail "Expected a numeric version in $1." ;;
  esac
  printf '%s' "$number"
}

[ -f "$root/Drift.app/Contents/Info.plist" ] || fail "Build Drift.app first with sh Source/build.sh."
[ -x "$tools/generate_keys" ] && [ -x "$tools/sign_update" ] ||
  fail "Run sh Source/build.sh to prepare the Sparkle 2.11.0 tools."
# A synced workspace can add Finder metadata to nested XPC services. Verify and
# archive the same snapshot outside that workspace without changing the original.
stage=$(mktemp -d "${TMPDIR:-/tmp}/drift-release.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
trap 'exit 1' HUP INT TERM
app="$stage/Drift.app"
plist="$app/Contents/Info.plist"
cp -RX "$root/Drift.app" "$app"
codesign --verify --deep --strict "$app"
require CFBundleIdentifier "$bundle"
require SUFeedURL "$releases/latest/download/appcast.xml"
for setting in SURequireSignedFeed SURequireFeedBundleIdentifier SUVerifyUpdateBeforeExtraction; do
  require "$setting" true bool
done
version=$(version_number CFBundleShortVersionString)
build=$(version_number CFBundleVersion)
minimum=$(version_number LSMinimumSystemVersion)
archive="Drift-$version.zip"
url="$releases/download/v$version/$archive"
output=${1:-"$root/build/release/v$version"}
case "$output" in /*) ;; *) output="$PWD/$output" ;; esac
case "$output" in "$root/Drift.app"/*) fail "Choose a directory outside Drift.app." ;; esac
[ ! -e "$output" ] && [ ! -L "$output" ] || fail "Choose a new directory. $output already exists."

# Reuse the exact bytes when the manual download went live before its feed.
if [ -n "${DRIFT_RELEASE_ZIP:-}" ]; then
  [ -f "$DRIFT_RELEASE_ZIP" ] || fail "Could not find the published ZIP."
  cp -X "$DRIFT_RELEASE_ZIP" "$stage/$archive"
else
  ditto -c -k --norsrc --noextattr --noacl --keepParent "$app" "$stage/$archive"
fi
cd "$stage"
ditto -x -k "$archive" check
[ "$(find check -mindepth 1 -maxdepth 1 -print)" = check/Drift.app ] ||
  fail "The ZIP must contain just Drift.app at its root."
cmp "$plist" check/Drift.app/Contents/Info.plist
codesign --verify --deep --strict check/Drift.app
mtree -c -p "$app" -k type,mode,link,sha256digest > build.spec
mtree -f build.spec -p check/Drift.app || fail "The archive differs from the release build."

# A rehearsal still checks the complete universal bundle and its archive.
if [ "${DRIFT_CHECK_ONLY:-0}" = 1 ]; then
  mkdir -p "$output"
  mv "$archive" "$output/"
  exit 0
fi

# The lookup flag prevents generate_keys from creating a replacement key.
public=$("$tools/generate_keys" --account "$account" -p) ||
  fail "Could not read the existing Sparkle public key for $account."
[ -n "$public" ] && [ "$public" = "$(value SUPublicEDKey)" ] ||
  fail "The Sparkle public key for $account must match SUPublicEDKey in Drift.app."

sign_update() { "$tools/sign_update" --account "$account" "$@"; }
signature=$(sign_update -p "$archive")
length=$(stat -f %z "$archive")
published=$(date -u '+%a, %d %b %Y %H:%M:%S +0000')
cat > appcast.xml <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Drift</title>
    <link>$releases</link>
    <description>Updates for Drift on macOS</description>
    <language>en</language>
    <sparkle:bundleIdentifier>$bundle</sparkle:bundleIdentifier>
    <item>
      <title>Drift $version</title>
      <pubDate>$published</pubDate>
      <sparkle:version>$build</sparkle:version>
      <sparkle:shortVersionString>$version</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>$minimum</sparkle:minimumSystemVersion>
      <enclosure url="$url" length="$length" type="application/octet-stream" sparkle:edSignature="$signature"/>
    </item>
  </channel>
</rss>
EOF

# Sparkle embeds the feed signature in the XML. Verify the final feed and the
# archive signature read back from its enclosure before exposing either file.
sign_update -p appcast.xml
sign_update --verify appcast.xml
enclosure() { xmllint --nonet --xpath "string(/rss/channel/item/enclosure/$1)" appcast.xml; }
[ "$(enclosure '@url')" = "$url" ] && [ "$(enclosure '@length')" = "$(stat -f %z "$archive")" ] ||
  fail "The signed feed points to a different archive."
sign_update --verify "$archive" "$(enclosure '@*[name()="sparkle:edSignature"]')"
shasum -a 256 "$archive" appcast.xml > SHA256SUMS
mkdir -p "$(dirname "$output")"
mkdir "$output"
mv "$archive" appcast.xml SHA256SUMS "$output/"
cd "$output"
shasum -a 256 -c SHA256SUMS
printf 'Prepared Drift %s (build %s) in %s\n' "$version" "$build" "$output"
