#!/usr/bin/env bash
# Report-only check for WeChat from the vendor macOS appcast. The Linux AppImage
# has no version source and is not checked. Writes nothing.
# Exit 0 when up to date or not declared, 10 when newer, 1 on error.
set -e
file="$1/pkgs/wechat/default.nix"
if [ ! -f "$file" ]; then exit 0; fi
cur=$(awk -F'"' '/version = "/{print $2; exit}' "$file" | cut -d- -f1)
latest=$(timeout 60 curl -sSfL https://dldir1.qq.com/weixin/mac/mac-release.xml | awk -F'[<>]' '/sparkle:shortVersionString/{print $3; exit}' || true)
if [ -z "$latest" ]; then echo "wechat: cannot read the macOS appcast"; exit 1; fi
if [ "$cur" = "$latest" ]; then exit 0; fi
echo "wechat (macOS): $cur -> $latest (report only; the Linux AppImage has no version source)"
exit 10
