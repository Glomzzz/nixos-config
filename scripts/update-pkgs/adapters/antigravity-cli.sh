#!/usr/bin/env bash
# Report-only check for antigravity-cli. Reads the pinned version from
# REPO/pkgs/antigravity-cli.nix and the latest pointer in the vendor bucket.
# Writes nothing. Exit 0 when up to date or not declared, 10 when newer, 1 on error.
set -e
file="$1/pkgs/antigravity-cli.nix"
if [ ! -f "$file" ]; then exit 0; fi
cur=$(awk -F'"' '/version = "/{print $2; exit}' "$file")
latest=$(timeout 60 curl -sSfL https://storage.googleapis.com/antigravity-public/antigravity-cli/latest | tr -d '[:space:]' || true)
if [ -z "$latest" ]; then echo "antigravity-cli: cannot read the latest pointer"; exit 1; fi
if [ "$cur" = "$latest" ]; then exit 0; fi
echo "antigravity-cli: $cur -> $latest (report only; buildId and sha512 come from the vendor manifest)"
exit 10
