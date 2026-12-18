#!/usr/bin/env -S nu --no-config-file
# Report-only checks for the two FFmpeg packages, whose versions come from web pages that nix-update cannot read.
#   ffmpeg91: the 9.x source tarball (pkgs/by-name/ffmpeg91/package.nix pins the version and the hash). The newest
#     tarball in the listing at https://ffmpeg.org/releases/ is the latest release.
#   ffmpeg-prebuilt: Martin Riedl's macOS arm64 release build (pkgs/by-name/ffmpeg-prebuilt/package.nix pins the
#     version, the build id and two hashes). The release section of https://ffmpeg.martin-riedl.de/ names the newest
#     build; the build id grows with every build, so it decides.
# Writes nothing. Exit 0: up to date or not declared. 10: newer. 1: error.

# The first quoted value of `key = "...";` in a package file, or "".
def field [file: string, key: string]: nothing -> string {
    let hits = (open --raw $file | lines | where {|l| $l =~ $'^\s*($key) = "' })
    if ($hits | is-empty) { return "" }
    ($hits | first | split row '"' | get -o 1 | default "")
}

# A version as a sortable string: every dot-separated number padded to the same width.
def sort-key [v: string]: nothing -> string {
    $v | split row "." | each {|n| $n | fill -a right -c "0" -w 8 } | str join "."
}

def get-page [url: string]: nothing -> record {
    ^timeout 60 curl -sSfL $url | complete
}

# 0, 10 or 1.
def check-ffmpeg91 [repo: string]: nothing -> int {
    let file = $"($repo)/pkgs/by-name/ffmpeg91/package.nix"
    if not ($file | path exists) { return 0 }
    let cur = (field $file "version")
    let page = (get-page "https://ffmpeg.org/releases/")
    if $page.exit_code != 0 {
        print "ffmpeg91: cannot read https://ffmpeg.org/releases/"
        return 1
    }
    let versions = ($page.stdout | parse --regex 'ffmpeg-(?P<v>[0-9]+(?:\.[0-9]+)*)\.tar\.xz"' | get v | uniq)
    if ($cur == "") or ($versions | is-empty) {
        print "ffmpeg91: cannot read the version"
        return 1
    }
    let latest = ($versions | sort-by {|v| sort-key $v } | last)
    if (sort-key $latest) <= (sort-key $cur) { return 0 }
    print $"ffmpeg91: ($cur) -> ($latest), report only: set version and hash in pkgs/by-name/ffmpeg91/package.nix, then check its configure-flag filter"
    10
}

# 0, 10 or 1.
def check-ffmpeg-prebuilt [repo: string]: nothing -> int {
    let file = $"($repo)/pkgs/by-name/ffmpeg-prebuilt/package.nix"
    if not ($file | path exists) { return 0 }
    let cur_version = (field $file "version")
    let cur_build = (field $file "build")
    let page = (get-page "https://ffmpeg.martin-riedl.de/")
    if $page.exit_code != 0 {
        print "ffmpeg-prebuilt: cannot read https://ffmpeg.martin-riedl.de/"
        return 1
    }
    # The page lists snapshot builds first and release builds after the heading below; only the latter carry a version.
    let parts = ($page.stdout | split row 'Download Release Build')
    let found = if ($parts | length) < 2 { [] } else {
        $parts | get 1 | parse --regex '/download/macos/arm64/(?P<build>[0-9]+)_(?P<version>[0-9]+(?:\.[0-9]+)*)/ffmpeg\.zip"'
    }
    if ($cur_build == "") or ($cur_version == "") or ($found | is-empty) {
        print "ffmpeg-prebuilt: cannot read the version"
        return 1
    }
    let latest = ($found | first)
    if ($latest.build | into int) <= ($cur_build | into int) { return 0 }
    print $"ffmpeg-prebuilt: ($cur_version) build ($cur_build) -> ($latest.version) build ($latest.build), report only: set version, build and both hashes in pkgs/by-name/ffmpeg-prebuilt/package.nix"
    10
}

def main [repo: string] {
    let statuses = [(check-ffmpeg91 $repo), (check-ffmpeg-prebuilt $repo)]
    if ($statuses | any {|s| $s == 1 }) { exit 1 }
    if ($statuses | any {|s| $s == 10 }) { exit 10 }
    exit 0
}
