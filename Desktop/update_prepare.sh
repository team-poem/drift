#!/bin/sh
# Compile the same Ed25519 verifier into Drift on both platforms.
set -eu
dest=$1
mkdir -p "$dest"
verify() (
    cd "$1"
    sha256sum -c - <<'CHECKSUMS'
c494da712122da7ff679fdcf318a5317e84972b6c950fe9d896212947797facd  monocypher.h
57eb914fc88136119bd41655cccb8c250048bf54d470540625186f8ab16f64be  monocypher.c
abc4fad381879f5c29176ebe014b9189956b3dfe0a3e36459b6990bc57212380  monocypher-ed25519.h
60fce3578fb00b00da96490653d993c4cb427b1e1be38183285c66e04d22cc18  monocypher-ed25519.c
CHECKSUMS
)
if [ -f "$dest/monocypher.c" ]; then
    verify "$dest"
    exit
fi
stage=$(mktemp -d "$dest/.monocypher.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
trap 'exit 1' HUP INT TERM
curl -fsSL --proto '=https' --proto-redir '=https' --retry 2 \
    https://monocypher.org/download/monocypher-4.0.3.tar.gz -o "$stage/source.tar.gz"
digest=8cc9bc341a66249016db9bd70e9142d8d0aef9945973744b1ac05dbc55d8ee66
printf '%s  %s\n' "$digest" "$stage/source.tar.gz" | sha256sum -c -
src=monocypher-4.0.3/src
for ext in c h; do
    tar -xOzf "$stage/source.tar.gz" "$src/monocypher.$ext" > "$stage/monocypher.$ext"
    tar -xOzf "$stage/source.tar.gz" "$src/optional/monocypher-ed25519.$ext" > "$stage/monocypher-ed25519.$ext"
done
verify "$stage"
mv "$stage"/*.c "$stage"/*.h "$dest/"
