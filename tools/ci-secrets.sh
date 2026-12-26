#!/bin/bash
# Run once on the machine with the signing key: hands it to GitHub Actions as encrypted secrets, so that CI and
# release builds carry the same signature and can update each other. Undo: gh secret delete <name>.
set -euo pipefail
conf=${1:-$HOME/.config/longcut/signing.properties} repo=norobb/longcut
get() { sed -n "s/^$1 *= *//p" "$conf"; }
store=$(get storeFile)
[ -f "$store" ] || { echo "no keystore at \"$store\" (from $conf)" >&2; exit 1; }
base64 -w0 "$store" | gh secret set SIGNING_KEYSTORE -R "$repo"
get password | tr -d '\n' | gh secret set SIGNING_PASSWORD -R "$repo"
get alias | tr -d '\n' | gh secret set SIGNING_ALIAS -R "$repo"
