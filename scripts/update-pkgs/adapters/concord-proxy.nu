#!/usr/bin/env -S nu --no-config-file
# Report-only check for concord-proxy and concord-tsnet. Both build from one source tree (pkgs/by-name/concord-proxy/src.nix, pinned
# by rev and hash), and their version is the release tag with the rebuild number after a dot: tag v0.1.0+3 is
# version 0.1.0.3, because a Nix version cannot carry a "+". nix-update would compare the tag with the version as
# written and report every release as an update, so this compares them after the same rewrite. Writes nothing.
# Exit 0: up to date or not declared. 10: newer. 1: error.

def first-version [file: string]: nothing -> string {
    let hits = (open --raw $file | lines | where {|l| $l =~ '^\s*version = "' })
    if ($hits | is-empty) { return "" }
    ($hits | first | split row '"' | get -o 1 | default "")
}

def main [repo: string] {
    let file = $"($repo)/pkgs/by-name/concord-proxy/package.nix"
    if not ($file | path exists) { exit 0 }
    let cur = (first-version $file)
    let fetch = (^timeout 60 curl -sSfL https://api.github.com/repos/concord-net/concord/releases/latest | complete)
    if $fetch.exit_code != 0 {
        print "concord-proxy: cannot read the latest release"
        exit 1
    }
    let parsed = (try { $fetch.stdout | from json } catch { null })
    if $parsed == null {
        print "concord-proxy: cannot read the latest release"
        exit 1
    }
    let tag = ($parsed | get -o tag_name | default "")
    let latest = ($tag | str replace -r '^v' '' | str replace '+' '.')
    if ($latest == "") or ($cur == "") {
        print "concord-proxy: cannot read the version"
        exit 1
    }
    if $cur == $latest { exit 0 }
    print ("concord-proxy: " + $cur + " -> " + $latest + " (tag " + $tag + "; report only: set rev and hash in pkgs/by-name/concord-proxy/src.nix, and version in concord-proxy and concord-tsnet)")
    exit 10
}
