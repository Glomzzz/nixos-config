#!/usr/bin/env -S nu --no-config-file
# Report-only check for cockpit-tools. Its version and URL sit in a let binding and the
# exported package is a symlinkJoin without src, so nix-update cannot rewrite them.
# Reads the pinned version from REPO/pkgs/by-name/cockpit-tools/package.nix and the latest GitHub
# release. Writes nothing. Exit 0: up to date or not declared. 10: newer. 1: error.

def first-version [file: string]: nothing -> string {
    let hits = (open --raw $file | lines | where {|l| $l =~ 'version = "' })
    if ($hits | is-empty) { return "" }
    ($hits | first | split row '"' | get -o 1 | default "")
}

def main [repo: string] {
    let file = $"($repo)/pkgs/by-name/cockpit-tools/package.nix"
    if not ($file | path exists) { exit 0 }
    let cur = (first-version $file)
    let fetch = (^timeout 60 curl -sSfL https://api.github.com/repos/jlcodes99/cockpit-tools/releases/latest | complete)
    if $fetch.exit_code != 0 {
        print "cockpit-tools: cannot read the latest release"
        exit 1
    }
    let parsed = (try { $fetch.stdout | from json } catch { null })
    if $parsed == null {
        print "cockpit-tools: cannot read the latest release"
        exit 1
    }
    let tag = ($parsed | get -o tag_name | default "")
    let latest = ($tag | str replace -r '^v' '')
    if ($latest == "") or ($cur == "") {
        print "cockpit-tools: cannot read the version"
        exit 1
    }
    if $cur == $latest { exit 0 }
    print ("cockpit-tools: " + $cur + " -> " + $latest + " (report only; update version and hash in pkgs/by-name/cockpit-tools/package.nix)")
    exit 10
}
