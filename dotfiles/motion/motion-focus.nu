#!/usr/bin/env nu
# Applies keyd's per-program bindings for the focused window (ryzome decisions 0010, 0024-0027). Watches niri's
# event stream; when the focused program changes, it runs `keyd bind reset` with that program's lines from
# keyd-binds.json: the pass-through lines for an exempt program (kitty, Emacs: they bind the standard
# themselves), the program's own table, or none (keyd.conf alone). keyd applies a bind to every keyboard, and
# keyd-application-mapper uses the same `bind reset` call.
#
# A window switch also leaves the selection and navigation layers (decisions 0020, 0024): `keyd do clear()`.
#
# Run by the motion-focus user service (modules/nixos/desktop/motion-keyd.nix).
# Test without touching keyd: nu motion-focus.nu dotfiles/motion/keyd-binds.json --dry-run --once

# niri events that can change which window has focus.
const FOCUS_EVENTS = ["WindowFocusChanged", "WindowOpenedOrChanged", "WindowClosed", "WindowsChanged", "WorkspaceActivated", "WorkspaceActiveWindowChanged"]

# The focused window's id and app_id; both empty when no window has focus.
def focused-window [niri: string] {
    let r = (^$niri msg --json focused-window | complete)
    if $r.exit_code != 0 {
        return {id: "", app: ""}
    }
    let w = ($r.stdout | str trim | from json)
    if $w == null { {id: "", app: ""} } else { {id: ($w.id? | default "" | into string), app: ($w.app_id? | default "")} }
}

# The state for an app_id: its name and bind lines. Exempt programs come first.
def state-for [binds: record, app: string] {
    let exempt = ($binds.exempt | where {|e| $app =~ $e.match })
    if ($exempt | is-not-empty) {
        return {name: ($exempt | first | get name), lines: $binds.passthrough}
    }
    let table = ($binds.apps | where {|a| $app =~ $a.match })
    if ($table | is-not-empty) {
        return {name: ($table | first | get name), lines: ($table | first | get binds)}
    }
    {name: "", lines: []}
}

# Applies a state's lines. Returns true when keyd accepted them.
def apply-state [keyd: string, state: record, app: string, dry_run: bool] {
    if $dry_run {
        print $"apply: app='($app)' table='($state.name)' bindings=($state.lines | length)"
        return true
    }
    let r = (^$keyd bind reset ...$state.lines | complete)
    if $r.exit_code != 0 {
        print -e $"motion-focus: keyd bind failed for '($app)': ($r.stderr | str trim)"
        return false
    }
    true
}

# Leaves any toggled keyd layer (selection, navigation).
def clear-layers [keyd: string, dry_run: bool] {
    if $dry_run {
        print "clear: layers"
        return
    }
    let r = (^$keyd do "clear()" | complete)
    if $r.exit_code != 0 {
        print -e $"motion-focus: keyd do clear\(\) failed: ($r.stderr | str trim)"
    }
}

def main [
    binds_file: string,
    --keyd: string = "keyd",
    --niri: string = "niri",
    --dry-run,
    --once  # apply the state of the focused window and exit
] {
    let binds = (open --raw $binds_file | from json)
    # keyd is called when the table changes. `applied` stays "unset" until keyd accepts a state, so a failed call is
    # retried on the next focus event. (No table is the name "".)
    mut applied = "unset"
    mut window = ""
    let first = (focused-window $niri)
    let first_state = (state-for $binds $first.app)
    if (apply-state $keyd $first_state $first.app $dry_run) {
        $applied = $first_state.name
    }
    $window = $first.id
    if $once { return }
    for line in (^$niri msg --json event-stream | lines) {
        let event = ($line | from json)
        if (($event | columns | first) in $FOCUS_EVENTS) {
            let w = (focused-window $niri)
            if $w.id != $window {
                clear-layers $keyd $dry_run
                $window = $w.id
            }
            let state = (state-for $binds $w.app)
            if $state.name != $applied {
                if (apply-state $keyd $state $w.app $dry_run) {
                    $applied = $state.name
                }
            }
        }
    }
}
