#!/usr/bin/env -S nu --no-config-file
# Report-only check for phono-model and phono-dict-base. Both come from HuggingFace's afirelily/Phono-P2C
# channels/stable.json, which nix-update cannot read; updates must keep their encoding_id and phono-core
# minor version aligned, so the package files are edited by hand.
# Writes nothing. Exit 0: up to date or not declared. 10: newer. 1: error.

const CHANNEL_URL = "https://huggingface.co/afirelily/Phono-P2C/raw/main/channels/stable.json"

def field [file: string, key: string]: nothing -> string {
    let hits = (open --raw $file | lines | where {|l| $l =~ $'^\s*($key) = "' })
    if ($hits | is-empty) { return "" }
    ($hits | first | split row '"' | get -o 1 | default "")
}

# Converts a channel spec like "beta01-rvq96@3" into the archive version "beta01-rvq96-3".
def spec-to-version [spec: string]: nothing -> string {
    let parts = ($spec | split row "@")
    if ($parts | length) != 2 { return "" }
    $"($parts | get 0)-($parts | get 1)"
}

# Picks the recommended series matching phono-core's major.minor, falling back to the highest key.
def pick-series [channel: record, core_version: string]: nothing -> string {
    let rec = ($channel | get -o recommended)
    if $rec == null { return "" }
    let keys = ($rec | columns)
    if ($keys | is-empty) { return "" }
    let core_parts = ($core_version | split row ".")
    let want = if ($core_parts | length) >= 2 { $"($core_parts | get 0).($core_parts | get 1)" } else { "" }
    if ($want != "") and ($want in $keys) { return $want }
    $keys | sort-by {|k| $k | split row "." | each {|n| $n | fill -a right -c "0" -w 8 } | str join "." } | last
}

def main [repo: string] {
    let model_file = $"($repo)/pkgs/by-name/phono-model/package.nix"
    let dict_file = $"($repo)/pkgs/by-name/phono-dict-base/package.nix"
    if (not ($model_file | path exists)) and (not ($dict_file | path exists)) { exit 0 }

    let core_file = $"($repo)/pkgs/by-name/phono-core/package.nix"
    let core_ver = if ($core_file | path exists) { field $core_file "version" } else { "" }

    let fetched = (^timeout 60 curl -sSfL $CHANNEL_URL | complete)
    let channel = if $fetched.exit_code == 0 { try { $fetched.stdout | from json } catch { null } } else { null }
    if $channel == null {
        print -e "phono-p2c: cannot read afirelily/Phono-P2C channels/stable.json"
        exit 1
    }

    let series = (pick-series $channel $core_ver)
    if $series == "" {
        print -e "phono-p2c: cannot determine recommended series from channels/stable.json"
        exit 1
    }
    let rec = ($channel.recommended | get $series)
    mut status = 0

    if ($model_file | path exists) {
        let cur = (field $model_file "version")
        let latest = (spec-to-version ($rec | get -o model | default ""))
        if ($cur == "") or ($latest == "") {
            print -e "phono-model: cannot read pinned or upstream version"
            exit 1
        }
        if $cur != $latest {
            print $"phono-model: ($cur) -> ($latest) \(series ($series), report only: update rev, version, hash and encodingId in pkgs/by-name/phono-model/package.nix\)"
            $status = 10
        }
    }

    if ($dict_file | path exists) {
        let cur = (field $dict_file "version")
        let dicts = ($rec | get -o dictionaries | default [])
        let first_dict = if ($dicts | is-empty) { "" } else { $dicts | first }
        let latest = (spec-to-version $first_dict)
        if ($cur == "") or ($latest == "") {
            print -e "phono-dict-base: cannot read pinned or upstream version"
            exit 1
        }
        if $cur != $latest {
            print $"phono-dict-base: ($cur) -> ($latest) \(series ($series), report only: update rev, version, hash and encodingId in pkgs/by-name/phono-dict-base/package.nix\)"
            $status = 10
        }
    }

    exit $status
}
