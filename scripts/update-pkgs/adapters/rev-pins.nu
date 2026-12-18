#!/usr/bin/env -S nu --no-config-file
# Report-only check for the packages pinned to one upstream commit. Upstream has no releases, so nix-update has no
# version to ask for; this compares the pinned rev with the head of the upstream default branch instead.
#
# The pinned date comes from the version (...-unstable-YYYY-MM-DD). A package with a grace period of N days is reported
# only when the head is more than N days newer than that date: zotero's main moves every day, and a bump there means a
# manual multi-hash refresh and an hours-long build, so a daily "newer" would only teach people to ignore the check.
# Writes nothing. Exit 0: up to date, inside the grace period, or not declared. 10: newer. 1: error.

const PINS = [
    {pkg: "fff-emacs-helper", repo: "Cbeck527/fff-emacs", grace: 0, how: "set rev, hash and cargoHash in pkgs/by-name/fff-emacs-helper/package.nix and the same rev in dotfiles/emacs (modules/feat/workspace/fff-search.el and tests/fff-tests.el); the helper and the Emacs package speak one protocol"},
    {pkg: "zotero", repo: "zotero/zotero", grace: 30, how: "bump rev, then set the hashes to lib.fakeHash and rebuild, as the header of pkgs/by-name/zotero/package.nix says"},
]

# The first quoted value of `key = "...";` in a package file, or "".
def field [file: string, key: string]: nothing -> string {
    let hits = (open --raw $file | lines | where {|l| $l =~ $'^\s*($key) = "' })
    if ($hits | is-empty) { return "" }
    ($hits | first | split row '"' | get -o 1 | default "")
}

# 0, 10 or 1.
def check-pin [repo: string, pin: record]: nothing -> int {
    let file = $"($repo)/pkgs/by-name/($pin.pkg)/package.nix"
    if not ($file | path exists) { return 0 }
    let rev = (field $file "rev")
    let version = (field $file "version")
    let pinned = ($version | parse --regex 'unstable-(?P<date>[0-9]{4}-[0-9]{2}-[0-9]{2})' | get -o date | default [] | first 1 | str join "")
    if ($rev == "") or ($pinned == "") {
        print $"($pin.pkg): cannot read the pinned rev or date"
        return 1
    }
    let fetch = (^timeout 60 curl -sSfL $"https://api.github.com/repos/($pin.repo)/commits?per_page=1" | complete)
    let parsed = if $fetch.exit_code == 0 { try { $fetch.stdout | from json } catch { null } } else { null }
    if ($parsed == null) or (($parsed | length) == 0) {
        print $"($pin.pkg): cannot read the head of ($pin.repo)"
        return 1
    }
    let head = ($parsed | first)
    if $head.sha == $rev { return 0 }
    let head_date = ($head.commit.committer.date | str substring 0..9)
    let ahead = ((($head_date | into datetime) - ($pinned | into datetime)) / 1day | math floor)
    if ($pin.grace > 0) and ($ahead <= $pin.grace) {
        if $ahead > 0 { print $"($pin.pkg): head of ($pin.repo) is ($ahead) days past the pin; reported after ($pin.grace)" }
        return 0
    }
    let old = ($rev | str substring 0..6)
    let new = ($head.sha | str substring 0..6)
    print $"($pin.pkg): ($old) dated ($pinned) -> ($new) dated ($head_date), report only: ($pin.how)"
    10
}

def main [repo: string] {
    let statuses = ($PINS | each {|p| check-pin $repo $p })
    if ($statuses | any {|s| $s == 1 }) { exit 1 }
    if ($statuses | any {|s| $s == 10 }) { exit 10 }
    exit 0
}
