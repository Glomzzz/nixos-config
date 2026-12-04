#!/usr/bin/env bash
# Gate for plannotator: each pinned hash must equal the SHA-256 that the upstream
# release publishes in its .sha256 sidecar for the same version. Read-only.
# Exit 0 when both match, 1 otherwise.
set -e
file="$1/pkgs/plannotator.nix"
version=$(awk -F'"' '/version = "/{print $2; exit}' "$file")
base="https://github.com/backnotprop/plannotator/releases/download/v$version"
fail=0
for asset in plannotator-linux-x64 plannotator-paste-linux-x64; do
  hex=$(timeout 120 curl -sSfL "$base/$asset.sha256" | awk '{print $1; exit}')
  sri=$(nix hash convert --hash-algo sha256 --to sri "$hex")
  if grep -q -F "$sri" "$file"; then
    echo "plannotator: $asset matches the upstream sidecar"
  else
    echo "plannotator: $asset does NOT match the upstream sidecar ($sri)"
    fail=1
  fi
done
exit $fail
