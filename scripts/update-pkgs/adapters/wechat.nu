#!/usr/bin/env -S nu --no-config-file
# Report-only check for WeChat from the vendor macOS appcast. The Linux AppImage
# has no version source and is not checked. Writes nothing.
# Exit 0 when up to date or not declared, 10 when newer, 1 on error.

def first-version [file: string]: nothing -> string {
    let hits = (open --raw $file | lines | where {|l| $l =~ 'version = "' })
    if ($hits | is-empty) { return "" }
    ($hits | first | split row '"' | get -o 1 | default "")
}

def main [repo: string] {
    let file = $"($repo)/pkgs/by-name/wechat/package.nix"
    if not ($file | path exists) { exit 0 }
    let cur = (first-version $file | split row "-" | first)
    let fetch = (^timeout 60 curl -sSfL https://dldir1.qq.com/weixin/mac/mac-release.xml | complete)
    let hits = if $fetch.exit_code == 0 { $fetch.stdout | lines | where {|l| $l =~ 'sparkle:shortVersionString' } } else { [] }
    let latest = if ($hits | is-empty) { "" } else { ($hits | first | split row -r '[<>]' | get -o 2 | default "") }
    if $latest == "" {
        print "wechat: cannot read the macOS appcast"
        exit 1
    }
    if $cur == $latest { exit 0 }
    print ("wechat (macOS): " + $cur + " -> " + $latest + " (report only; the Linux AppImage has no version source)")
    exit 10
}
