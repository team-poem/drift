#!/bin/sh
set -eu
cd "$(dirname "$0")"
sh sqlite_prepare.sh "${INCLUDE:-../build/include}"
sh update_prepare.sh "${INCLUDE:-../build/include}"
sh json_prepare.sh "${INCLUDE:-../build/include}"
