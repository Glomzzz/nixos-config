#!/usr/bin/env -S nu --no-config-file
# Gate for plannotator: each pinned hash must equal the SHA-256 that the upstream
# release publishes in its .sha256 sidecar for the same version. Read-only.
# Exit 0 when all of them match, 1 otherwise.

def first-version [file: string]: nothing -> string {
    let hits = (open --raw $file | lines | where {|l| $l =~ 'version = "' })
    if ($hits | is-empty) { return "" }
    ($hits | first | split row '"' | get -o 1 | default "")
}

def main [repo: string] {
    let file = $"($repo)/pkgs/by-name/plannotator/package.nix"
    let version = (first-version $file)
    let base = $"https://github.com/backnotprop/plannotator/releases/download/v($version)"
    mut failed = false
    for asset in ["plannotator-linux-x64", "plannotator-paste-linux-x64", "plannotator-darwin-arm64"] {
        let side = (^timeout 120 curl -sSfL $"($base)/($asset).sha256" | complete)
        let first_line = ($side.stdout | lines | get -o 0 | default "")
        let hex = ($first_line | split row -r '\s+' | get -o 0 | default "")
        let sri = (^nix hash convert --hash-algo sha256 --to sri $hex | str trim)
        if (open --raw $file | str contains $sri) {
            print $"plannotator: ($asset) matches the upstream sidecar"
        } else {
            print ("plannotator: " + $asset + " does NOT match the upstream sidecar (" + $sri + ")")
            $failed = true
        }
    }
    if $failed { exit 1 }
}
