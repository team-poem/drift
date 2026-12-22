#!/bin/sh
# Install the extracted Linux release for the current user.
set -eu
fail() { printf 'Drift: %s\n' "$*" >&2; exit 1; }

case "$#:${1-}" in
    '0:') action=install ;;
    '1:--uninstall') action=uninstall ;;
    *) fail "Usage: sh install.sh [--uninstall]" ;;
esac

data=${XDG_DATA_HOME:-"$HOME/.local/share"}
config=${XDG_CONFIG_HOME:-"$HOME/.config"}
for base in "$data" "$config"; do
    case "$base" in
        *[[:cntrl:]]*) fail "Control characters in a directory name are unsupported." ;;
        /*) ;;
        *) fail "Use absolute paths for HOME and XDG directories." ;;
    esac
done

name=team-poem-drift
app=$data/$name
launcher=$data/applications/$name.desktop
login=$config/autostart/$name.desktop
files='drift drift.png LICENSE NOTICE JSON-LICENSE.txt install.sh'
# Escape Exec argument syntax first, then desktop-entry backslashes.
exe=$(printf '%s\n' "$app/drift" | sed 's/[\\"$`]/\\&/g; s/%/%%/g; s/\\/\\\\/g')
icon=$(printf '%s\n' "$app/drift.png" | sed 's/\\/\\\\/g')

manifest() (
    cd "$1"
    for file in $files; do sha256sum "$name/$file"; done
    sha256sum "applications/$name.desktop"
)

# Manage only the original files from an earlier installation. Never
# follow links or replace a different launcher that happens to share its ID.
if [ -e "$app" ] || [ -L "$app" ] || [ -e "$launcher" ] || [ -L "$launcher" ]; then
    [ -d "$app" ] && [ ! -L "$app" ] || fail "Unexpected path at $app"
    for file in $files .installed; do
        [ -f "$app/$file" ] && [ ! -L "$app/$file" ] || fail "Unexpected file at $app/$file"
    done
    [ -f "$launcher" ] && [ ! -L "$launcher" ] || fail "Unexpected launcher at $launcher"
    manifest "$data" | cmp -s - "$app/.installed" || fail "Installed files have changed. Kept $app and $launcher."
elif [ "$action" = uninstall ]; then
    printf 'Drift is not installed in %s.\n' "$data"
    exit 0
fi

if [ "$action" = uninstall ]; then
    if [ -f "$login" ] && [ ! -L "$login" ] &&
       grep -Fxq 'X-Team-Poem-Drift=true' "$login" && grep -Fxq "Exec=\"$exe\"" "$login"; then
        rm "$login"
    fi
    rm "$launcher"
    for file in $files .installed; do rm "$app/$file"; done
    rmdir "$app" 2>/dev/null || printf 'Kept extra files in %s.\n' "$app"
    printf 'Drift uninstalled. Settings and progress remain in %s/drift.\n' "$config"
    exit 0
fi

src=$(CDPATH='' cd -P -- "$(dirname -- "$0")" && pwd)
mkdir -p "$data/applications"
stage=$(mktemp -d "$data/.drift-XXXXXXXX")
trap 'rm -rf "$stage"' 0
trap 'exit 1' 1 2 15
mkdir "$stage/$name" "$stage/applications"
for file in $files; do
    [ -f "$src/$file" ] || fail "Missing release file $src/$file"
    cp "$src/$file" "$stage/$name/$file"
done
chmod 755 "$stage/$name/drift" "$stage/$name/install.sh"
cat > "$stage/applications/$name.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Drift
Comment=Follow system activity with a desktop whale
Comment[ko]=데스크톱 고래와 함께 시스템 사용량을 확인하세요
Exec="$exe" --show
Icon=$icon
Terminal=false
Categories=System;Monitor;
StartupNotify=false
EOF
manifest "$stage" > "$stage/$name/.installed"
[ -d "$app" ] || mkdir -m 700 "$app"
for file in $files; do mv -f "$stage/$name/$file" "$app/$file"; done
mv -f "$stage/applications/$name.desktop" "$launcher"
mv -f "$stage/$name/.installed" "$app/.installed"
printf 'Installed %s. Open Drift from your applications menu.\n' "$app/drift"
