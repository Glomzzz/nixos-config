#!/usr/bin/env -S nu --no-config-file
# Checks the Firefox motion keys (dotfiles/firefox/motion-keys): builds this host's Firefox, starts it headless
# with a throwaway profile and MOTION_KEYS_SELFTEST set, and compares the self-test's results. The inputs page is
# served over http, since content actors do not serve data: URIs. Needs python3 for the server.
#
#   nu tests/firefox-motion-keys/run.nu

const PORT = 18765

def main [] {
    let root = ($env.FILE_PWD | path join ".." ".." | path expand)
    let drv = (^nix eval --impure --raw $"($root)#nixosConfigurations.nixos.config.home-manager.users.glom.home.packages" --apply 'ps: (builtins.head (builtins.filter (p: (p.pname or "") == "firefox") ps)).drvPath' | str trim)
    let firefox = (^nix build --no-link --print-out-paths $"($drv)^out" | str trim)
    let www = (^mktemp -d | str trim)
    '<!doctype html><title>gamma</title><body><input id="one"><textarea id="two"></textarea></body>' | save -f ($www | path join "index.html")
    let profile = (^mktemp -d | str trim)
    let result = ($profile | path join "selftest.json")
    let server = (job spawn { ^timeout 120 python3 -m http.server $PORT --bind 127.0.0.1 --directory $www | complete })
    sleep 1sec
    with-env {MOTION_KEYS_SELFTEST: $result, MOTION_KEYS_SELFTEST_URL: $"http://127.0.0.1:($PORT)/index.html", MOZ_HEADLESS: "1"} {
        ^timeout 90 ($firefox | path join "bin" "firefox") --headless --no-remote --profile $profile about:blank | complete | ignore
    }
    job kill $server
    if not ($result | path exists) {
        print "self-test wrote no result"
        exit 1
    }
    let got = (open --raw $result | from json)
    rm -rf $www $profile
    let want = {
        picker_opens: "tabs",
        picker_starts_on_selected: "alpha",
        picker_next: "beta",
        picker_outline: ["beta"],
        picker_does_not_switch: "alpha",
        picker_previous: "alpha",
        picker_first: "alpha",
        picker_filter: "beta",
        picker_filter_count: 1,
        picker_switch: "beta",
        picker_closed: null,
        palette_opens: "palette",
        palette_filter: ["File: New Tab"],
        palette_closed: null,
        hints_count: 2,
        hints_labels: ["a", "s"],
        hints_blur: "",
        hints_cancel_refocus: "two",
        hints_focus: "two",
        hints_labels_after: [],
        paragraph_next: [7, 7],
        paragraph_previous: [7, 7],
        paragraph_previous_again: [0, 0],
        paragraph_extend: [1, 7],
        paragraph_select: [7, 12],
    }
    let results = ($want | columns | each {|name| {name: $name, ok: (($got | get -o $name) == ($want | get $name))} })
    for r in $results { print ($r.name + " " + ($r.ok | into string)) }
    if ($got | get -o error) != null { print ("error " + $got.error) }
    if (($results | where ok == false | is-not-empty) or (($got | get -o error) != null)) { exit 1 }
}
