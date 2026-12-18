#!/usr/bin/env -S nu --no-config-file
# remove-nix-access-tokens CONFIG_FILE: removes persistent access-token assignments, and their continuation lines,
# from a Nix user config without copying their values. The file is replaced atomically. No backup is made.

const ASSIGNMENT = '^[ \t]*(extra-)?access-tokens[ \t]*='

def fail [message: string] {
    error make {msg: $"config: ($message)"}
}

def scrub [path: string] {
    # %F is "regular empty file" for a zero-length file, so the type is read from the mode bits instead.
    let st = (^stat -c "%f|%u|%i|%d|%Y" $path | complete)
    if $st.exit_code != 0 {
        if ($st.stderr | str contains "No such file") {
            return
        }
        error make {msg: "generic"}
    }
    let fields = ($st.stdout | str trim | split row "|")
    # %f is the raw mode in hex: the S_IFMT bits 0x8000 mean a regular file, 0xa000 a symlink.
    let kind = ((($fields | get 0) | into int --radix 16) / 4096 | math floor | into int)
    if ((($kind) != 8) or (($fields | get 1) != (^id -u | str trim))) {
        fail "Nix user config must be an owned regular file, not a symlink."
    }
    let inode = ($fields | get 2)
    let original = (open --raw $path)
    if ((^stat -c "%i" $path | complete | get stdout | str trim) != $inode) {
        fail "Nix user config changed while opening it; retry activation."
    }

    let pieces = ($original | split row "\n")
    let last = (($pieces | length) - 1)
    mut kept = ""
    mut dropping = false
    for i in 0..<($pieces | length) {
        let piece = ($pieces | get $i)
        let text = (if $i < $last { $piece + "\n" } else { $piece })
        if $dropping or ($piece =~ $ASSIGNMENT) {
            $dropping = (($piece | str trim --right --char "\r") | str ends-with "\\")
        } else {
            $kept = $kept + $text
        }
    }
    if $kept == $original {
        return
    }

    let dir = ($path | path dirname)
    let temporary = (^mktemp $"--tmpdir=($dir)" .nix-conf.XXXXXX | str trim)
    try {
        $kept | save -f --raw $temporary
        ^sync --data $temporary
        let now = (^stat -c "%i|%d|%Y" $path | str trim)
        if $now != ([$inode ($fields | get 3) ($fields | get 4)] | str join "|") {
            fail "Nix user config changed during cleanup; retry activation."
        }
        ^mv -f $temporary $path
    } catch {|err|
        ^rm -f $temporary
        error make {msg: $err.msg}
    }
    print "Removed persistent Nix access-token assignments; no credential backup was created."
}

def main [config?: string] {
    if ($config == null) {
        print -e "usage: remove-nix-access-tokens CONFIG_FILE"
        exit 2
    }
    try {
        scrub $config
    } catch {|err|
        if ($err.msg | str starts-with "config: ") {
            print -e ($err.msg | str replace "config: " "")
        } else {
            print -e "Could not clean the Nix user config; no credential values were logged."
        }
        exit 1
    }
}
