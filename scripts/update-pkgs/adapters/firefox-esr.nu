#!/usr/bin/env -S nu --no-config-file
# Report-only check for the Firefox ESR runtime used by Zotero. Reads the pinned
# version from REPO/pkgs/by-name/zotero/firefox-esr-153-bin.nix and the newest 153 ESR in
# the Mozilla release index. Writes nothing. Exit 0 when up to date or not
# declared, 10 when newer, 1 on error.

def first-version [file: string]: nothing -> string {
    let hits = (open --raw $file | lines | where {|l| $l =~ 'version = "' })
    if ($hits | is-empty) { return "" }
    ($hits | first | split row '"' | get -o 1 | default "")
}

# Newest 153.x.y esr name in the index, compared numerically (sort -V picks the same one for these versions).
def newest-esr [body: string]: nothing -> string {
    let found = ($body | ^grep -o -E '153[.][0-9]+[.][0-9]+esr' | complete | get stdout | lines | uniq)
    if ($found | is-empty) { return "" }
    let key = {|v| let p = ($v | str replace 'esr' '' | split row '.' | each {|n| $n | into int }); (($p | get 0) * 1000000) + (($p | get 1) * 1000) + ($p | get 2) }
    $found | skip 1 | reduce -f ($found | first) {|it, acc| if (do $key $it) > (do $key $acc) { $it } else { $acc } }
}

def main [repo: string] {
    let file = $"($repo)/pkgs/by-name/zotero/firefox-esr-153-bin.nix"
    if not ($file | path exists) { exit 0 }
    let cur = (first-version $file)
    let fetch = (^timeout 120 curl -sSfL https://archive.mozilla.org/pub/firefox/releases/ | complete)
    let latest = if $fetch.exit_code == 0 { newest-esr $fetch.stdout } else { "" }
    if $latest == "" {
        print "firefox-esr: cannot read the Mozilla release index"
        exit 1
    }
    if $cur == $latest { exit 0 }
    print ("firefox-esr 153: " + $cur + " -> " + $latest + " (report only; Zotero is built against this runtime)")
    exit 10
}
