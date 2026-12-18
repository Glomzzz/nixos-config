#!/usr/bin/env -S nu --no-config-file
# Report-only check for antigravity-cli. Its version comes from a `latest` pointer on
# storage.googleapis.com/antigravity-public/antigravity-cli, which nix-update cannot read; the buildId and the
# sha512 hash of the tarball are refreshed from the vendor manifest by hand.
# Writes nothing. Exit 0: up to date or not declared. 10: newer. 1: error.

def main [repo: string] {
    let file = $"($repo)/pkgs/by-name/antigravity-cli/package.nix"
    if not ($file | path exists) { exit 0 }
    let cur = (open --raw $file | lines | where {|l| $l =~ '^\s*version = "' } | first | split row '"' | get -o 1 | default "")
    if $cur == "" {
        print -e "antigravity-cli: cannot read the pinned version"
        exit 1
    }
    let fetched = (^timeout 60 curl -sSfL https://storage.googleapis.com/antigravity-public/antigravity-cli/latest | complete)
    let latest = ($fetched.stdout | str replace --all --regex '\s' '')
    if ($fetched.exit_code != 0) or ($latest == "") {
        print -e "antigravity-cli: cannot read the latest pointer"
        exit 1
    }
    if $cur == $latest { exit 0 }
    print ("antigravity-cli: " + $cur + " -> " + $latest + " (report only; buildId and sha512 come from the vendor manifest)")
    exit 10
}
