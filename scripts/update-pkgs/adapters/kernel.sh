#!/usr/bin/env bash
# Report-only check for the pinned kernel in hardware/zephyrus/kernel.nix against
# the newest 7.3.x release on kernel.org. Writes nothing. A bump needs a hardware
# check of the laptop panel. Exit 0 when up to date or not declared, 10 when newer, 1 on error.
set -e
file="$1/hardware/zephyrus/kernel.nix"
if [ ! -f "$file" ]; then exit 0; fi
cur=$(awk -F'"' '/version = "/{print $2; exit}' "$file")
latest=$(timeout 120 curl -sSfL https://www.kernel.org/releases.json | python3 -c 'import json,sys
d=json.load(sys.stdin)
vs=[r["version"] for r in d["releases"] if r["version"].startswith("7.3.")]
print(max(vs, key=lambda v: int(v.split(".")[2])))' || true)
if [ -z "$latest" ]; then echo "kernel: cannot read kernel.org releases"; exit 1; fi
if [ "$cur" = "$latest" ]; then exit 0; fi
echo "kernel 7.3 series: $cur -> $latest (report only; test the laptop panel before bumping)"
exit 10
