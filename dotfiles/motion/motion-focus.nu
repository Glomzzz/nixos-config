#!/usr/bin/env nu
# Turns keyd's motion layer off while an exempt app has focus. kitty and emacs bind the motion keys themselves;
# kitty also hosts the nushell prompt, pi and the scrollback viewer. Watches niri's event stream and, when the
# focused window changes, runs `keyd bind reset` with the pass-through lines from keyd-passthrough.txt (exempt
# app) or with none (the layer is back). keyd applies a bind to every keyboard, and keyd-application-mapper uses
# the same `bind reset` call.
#
# Run by the motion-focus user service (modules/nixos/desktop/motion-keyd.nix).
# Test without touching keyd: nu motion-focus.nu --dry-run dotfiles/motion/keyd-passthrough.txt

# Applications whose own keys stay native.
const EXEMPT = ["kitty", "emacs"]

# niri events that can change which window has focus.
const FOCUS_EVENTS = ["WindowFocusChanged", "WindowOpenedOrChanged", "WindowClosed", "WindowsChanged", "WorkspaceActivated", "WorkspaceActiveWindowChanged"]

# The app_id of the focused window, or "" when no window has focus.
def focused-app [niri: string] {
    let r = (^$niri msg --json focused-window | complete)
    if $r.exit_code != 0 {
        return ""
    }
    let w = ($r.stdout | str trim | from json)
    if $w == null { "" } else { $w.app_id? | default "" }
}

# Applies the state for app: the pass-through lines when app is exempt, otherwise none (the config alone).
# Returns true when keyd accepted it.
def apply-state [keyd: string, passthrough: list<string>, app: string, dry_run: bool] {
    let exempt = ($app in $EXEMPT)
    let lines = if $exempt { $passthrough } else { [] }
    if $dry_run {
        print $"apply: app='($app)' exempt=($exempt) bindings=($lines | length)"
        return true
    }
    let r = (^$keyd bind reset ...$lines | complete)
    if $r.exit_code != 0 {
        print -e $"motion-focus: keyd bind failed for '($app)': ($r.stderr | str trim)"
        return false
    }
    true
}

def main [
    passthrough_file: string,
    --keyd: string = "keyd",
    --niri: string = "niri",
    --dry-run,
] {
    let passthrough = (open --raw $passthrough_file | lines | where {|l| $l != "" })
    # Only the exempt state matters to keyd, so keyd is called when that state flips (kitty to emacs needs no call).
    # `applied` stays "unset" until keyd accepts a state, so a failed call is retried on the next focus event.
    mut applied = "unset"
    let first = (focused-app $niri)
    let first_state = (if ($first in $EXEMPT) { "exempt" } else { "normal" })
    if (apply-state $keyd $passthrough $first $dry_run) {
        $applied = $first_state
    }
    for line in (^$niri msg --json event-stream | lines) {
        let event = ($line | from json)
        if (($event | columns | first) in $FOCUS_EVENTS) {
            let app = (focused-app $niri)
            let state = (if ($app in $EXEMPT) { "exempt" } else { "normal" })
            if $state != $applied {
                if (apply-state $keyd $passthrough $app $dry_run) {
                    $applied = $state
                }
            }
        }
    }
}
