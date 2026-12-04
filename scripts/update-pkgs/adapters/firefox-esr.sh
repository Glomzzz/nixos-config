#!/usr/bin/env bash
# Report-only check for the Firefox ESR runtime used by Zotero. Reads the pinned
# version from REPO/pkgs/zotero/firefox-esr-153-bin.nix and the newest 153 ESR in
# the Mozilla release index. Writes nothing. Exit 0 when up to date or not
# declared, 10 when newer, 1 on error.
set -e
file="$1/pkgs/zotero/firefox-esr-153-bin.nix"
if [ ! -f "$file" ]; then exit 0; fi
cur=$(awk -F'"' '/version = "/{print $2; exit}' "$file")
latest=$(timeout 120 curl -sSfL https://archive.mozilla.org/pub/firefox/releases/ | grep -o -E '153[.][0-9]+[.][0-9]+esr' | sort -V -u | tail -n 1 || true)
if [ -z "$latest" ]; then echo "firefox-esr: cannot read the Mozilla release index"; exit 1; fi
if [ "$cur" = "$latest" ]; then exit 0; fi
echo "firefox-esr 153: $cur -> $latest (report only; Zotero is built against this runtime)"
exit 10
