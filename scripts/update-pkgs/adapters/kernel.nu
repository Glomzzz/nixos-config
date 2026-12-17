#!/usr/bin/env -S nu --no-config-file
# Report-only check for the pinned kernel in hardware/zephyrus/kernel.nix against
# the newest 7.3.x release on kernel.org. Writes nothing. A bump needs a hardware
# check of the laptop panel. Exit 0 when up to date or not declared, 10 when newer, 1 on error.

def first-version [file: string]: nothing -> string {
    let hits = (open --raw $file | lines | where {|l| $l =~ 'version = "' })
    if ($hits | is-empty) { return "" }
    ($hits | first | split row '"' | get -o 1 | default "")
}

# The 7.3.x release with the highest patch number. The first one wins a tie, as Python's max() does.
def newest-73 [body: string]: nothing -> string {
    let versions = (try { $body | from json | get releases | get version | where {|v| $v starts-with "7.3." } } catch { [] })
    if ($versions | is-empty) { return "" }
    let patch = {|v| $v | split row '.' | get 2 | into int }
    $versions | skip 1 | reduce -f ($versions | first) {|it, acc| if (do $patch $it) > (do $patch $acc) { $it } else { $acc } }
}

def main [repo: string] {
    let file = $"($repo)/hardware/zephyrus/kernel.nix"
    if not ($file | path exists) { exit 0 }
    let cur = (first-version $file)
    if $cur == "" { exit 0 }
    let fetch = (^timeout 120 curl -sSfL https://www.kernel.org/releases.json | complete)
    let latest = if $fetch.exit_code == 0 { newest-73 $fetch.stdout } else { "" }
    if $latest == "" {
        print "kernel: cannot read kernel.org releases"
        exit 1
    }
    if $cur == $latest { exit 0 }
    print ("kernel 7.3 series: " + $cur + " -> " + $latest + " (report only; test the laptop panel before bumping)")
    exit 10
}
