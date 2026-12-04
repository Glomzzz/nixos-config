#!/usr/bin/env bash
# Report-only check for cherry-studio. Its version and URL sit in a let binding and the
# exported package is a symlinkJoin without src, so nix-update cannot rewrite them.
# Reads the pinned version from REPO/pkgs/cherry-studio.nix and the latest GitHub
# release. Writes nothing. Exit 0: up to date or not declared. 10: newer. 1: error.
set -e
file="$1/pkgs/cherry-studio.nix"
if [ ! -f "$file" ]; then exit 0; fi
cur=$(awk -F'"' '/version = "/{print $2; exit}' "$file")
tag=$(timeout 60 curl -sSfL https://api.github.com/repos/CherryHQ/cherry-studio/releases/latest | jq -r '.tag_name // empty') || { echo "cherry-studio: cannot read the latest release"; exit 1; }
latest=${tag#v}
if [ -z "$latest" ] || [ -z "$cur" ]; then echo "cherry-studio: cannot read the version"; exit 1; fi
if [ "$cur" = "$latest" ]; then exit 0; fi
echo "cherry-studio: $cur -> $latest (report only; edit the let binding by hand)"
exit 10
