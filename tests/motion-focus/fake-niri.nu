#!/usr/bin/env nu
# A stand-in for niri in tests/motion-focus/run.nu: the focused window is the JSON in FAKE_DIR/focus, and the
# event stream is FAKE_DIR/events, followed as it grows.
def --wrapped main [...args] {
    let dir = $env.FAKE_DIR
    match ($args | last) {
        "focused-window" => { print (open --raw ($dir | path join focus)) }
        "event-stream" => { ^tail -n +1 -f ($dir | path join events) }
    }
}
