#!/usr/bin/env nu
# Tests dotfiles/motion/motion-focus.nu against a fake keyd and niri (fake-keyd.nu, fake-niri.nu): a bind that
# fails while keyd is down is retried once keyd is up, a keyd restart gets the table again, a focus change gets the
# new program's table, and an idle keyd is left alone.
#
#   nu tests/motion-focus/run.nu

def main [] {
    let here = $env.FILE_PWD
    let root = ($here | path join ../.. | path expand)
    let dir = (^mktemp -d | str trim)
    let socket = ($dir | path join socket)
    let log = ($dir | path join log)
    "" | save -f $log
    "" | save -f ($dir | path join events)
    '{"id": 1, "app_id": "firefox"}' | save -f ($dir | path join focus)
    # keyd is down: no socket, and two binds fail.
    "2" | save -f ($dir | path join fail)
    let firefox = "control.h = C-S-f1"
    let qq = "control.h = toggle(nav)"
    let count = {|line| open --raw $log | lines | where {|l| $l == $"bind ($line)" } | length }
    let job = (with-env {FAKE_DIR: $dir} {
        job spawn {
            ^nu --no-config-file ($root | path join dotfiles/motion/motion-focus.nu) ($root | path join dotfiles/motion/keyd-binds.json) --keyd ($here | path join fake-keyd.nu) --niri ($here | path join fake-niri.nu) --socket $socket --interval 200ms
        }
    })
    mut results = []
    sleep 700ms
    $results = ($results | append {name: "no bind while keyd is down", ok: ((do $count $firefox) == 0)})
    "" | save -f $socket
    sleep 1sec
    $results = ($results | append {name: "bind once keyd is up and binds succeed", ok: ((do $count $firefox) == 1)})
    sleep 700ms
    $results = ($results | append {name: "no repeat bind while keyd stays up", ok: ((do $count $firefox) == 1)})
    rm $socket
    sleep 50ms
    "" | save -f $socket
    sleep 700ms
    $results = ($results | append {name: "bind again after keyd restarts", ok: ((do $count $firefox) == 2)})
    '{"id": 2, "app_id": "QQ"}' | save -f ($dir | path join focus)
    '{"WindowFocusChanged": {"id": 2}}' + (char nl) | save -a ($dir | path join events)
    sleep 700ms
    $results = ($results | append {name: "focus change binds the new program", ok: ((do $count $qq) == 1)})
    job kill $job
    ^pkill -f ($dir | path join events) | complete | ignore
    ^pkill -f $"--socket ($socket)" | complete | ignore
    for r in $results { print $"(if $r.ok { 'ok  ' } else { 'FAIL' }) ($r.name)" }
    if ($results | any {|r| not $r.ok }) {
        print (open --raw $log)
        rm -rf $dir
        exit 1
    }
    rm -rf $dir
}
