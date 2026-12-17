#!/usr/bin/env nu
# concord-check: runs `concord -t` on a rendered profile and fails on anything stronger than `info`.
# Concord skips an unsupported key or node with a warning and still starts, so a profile that loads is not enough:
# a dropped node or rule must stop the start instead of going unnoticed (plans/concord-migration.md).
# Usage: concord-check <profile> --concord <path-to-concord> [--android]

def main [
    profile: string
    --concord: string = "concord"
    --android
] {
    let args = (if $android { ["-t" "-c" $profile "--android"] } else { ["-t" "-c" $profile] })
    let result = (do { ^$concord ...$args } | complete)
    let parsed = (try { $result.stdout | from json } catch { null })
    if $parsed == null {
        print -e $"concord-check: no JSON from concord -t: ($result.stderr | str trim)"
        exit 1
    }
    let error = ($parsed | get -o error)
    if $error != null {
        print -e $"concord-check: ($error)"
        exit 1
    }
    let warnings = ($parsed | get -o warnings | default [])
    for entry in $warnings {
        print -e $"concord-check: ($entry.level) ($entry.code) ($entry.path): ($entry.message)"
    }
    let serious = ($warnings | where {|entry| $entry.level != "info" })
    if not ($serious | is-empty) {
        print -e $"concord-check: ($serious | length) warning(if ($serious | length) == 1 { '' } else { 's' }) above info level; refusing the profile"
        exit 1
    }
}
