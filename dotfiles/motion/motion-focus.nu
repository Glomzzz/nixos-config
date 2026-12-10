#!/usr/bin/env nu
# Applies keyd's per-program bindings for the focused window (ryzome decisions 0010, 0024-0027). Watches niri's
# event stream; when the focused program changes, it runs `keyd bind reset` with that program's lines from
# keyd-binds.json: the pass-through lines for an exempt program (kitty, Emacs: they bind the standard
# themselves), the program's own table, or none (keyd.conf alone). keyd applies a bind to every keyboard, and
# keyd-application-mapper uses the same `bind reset` call.
#
# A window switch also leaves the selection and navigation layers (decisions 0020, 0024). keyd has no IPC call for
# clear(): `keyd do` takes a macro and would type the text. So when `keyd listen` reports either layer on, the
# watcher runs `keyd reload`, which rebuilds the keyboard state with no layer on, and applies the table again.
# keyd releases held keys on a reload, so it runs only while a layer is on.
#
# keyd forgets runtime bindings when it restarts (a nixos-rebuild switch restarts it), and a bind fails while it is
# down. So every --interval the watcher checks keyd's socket: when the socket is new, or the last bind failed, it
# applies the focused program's table again. This also covers a login where the watcher starts before keyd.
#
# Run by the motion-focus user service (modules/nixos/desktop/motion-keyd.nix).
# Test without touching keyd: nu motion-focus.nu dotfiles/motion/keyd-binds.json --dry-run --once
# tests/motion-focus/run.nu runs it against a fake keyd and niri.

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

# The toggled layers this watcher leaves on a window switch.
const LEFT_LAYERS = ["select", "nav"]

# The keyd layers that are on. `keyd listen` prints the current state when it connects ("/main", then "+layer" for
# each active layer) and then waits for changes, so it is stopped after a short time.
def active-layers [keyd: string, timeout: string] {
    let r = (^$timeout --signal=KILL 0.2 $keyd listen | complete)
    $r.stdout | lines | where {|l| $l | str starts-with "+" } | each {|l| $l | str substring 1.. }
}

# Leaves the selection and navigation layers. Returns true when keyd was reloaded, which drops the runtime bindings.
def clear-layers [keyd: string, timeout: string, dry_run: bool] {
    if $dry_run {
        print "clear: layers"
        return false
    }
    if not (active-layers $keyd $timeout | any {|l| $l in $LEFT_LAYERS }) {
        return false
    }
    let r = (^$keyd reload | complete)
    if $r.exit_code != 0 {
        print -e $"motion-focus: keyd reload failed: ($r.stderr | str trim)"
        return false
    }
    true
}

# Which keyd process owns the socket: its inode and time, which change when keyd restarts. Empty while keyd is down.
def keyd-instance [socket: string] {
    let s = (try { ls -l $socket | first } catch { null })
    if $s == null { "" } else { $"($s.inode) ($s.modified)" }
}

def main [
    binds_file: string,
    --keyd: string = "keyd",
    --niri: string = "niri",
    --timeout: string = "timeout",  # coreutils timeout, which stops `keyd listen`
    --socket: string = "/var/run/keyd.socket",  # keyd's socket, checked for a restart
    --interval: duration = 2sec,  # how often keyd's socket is checked
    --dry-run,
    --once  # apply the state of the focused window and exit
] {
    let binds = (open --raw $binds_file | from json)
    # keyd is called when the table changes. `applied` stays "unset" until keyd accepts a state, so a failed call is
    # retried on the next focus event or check. (No table is the name "".)
    mut applied = "unset"
    mut window = ""
    mut instance = (keyd-instance $socket)
    let first = (focused-window $niri)
    let first_state = (state-for $binds $first.app)
    if (apply-state $keyd $first_state $first.app $dry_run) {
        $applied = $first_state.name
    }
    $window = $first.id
    if $once { return }
    # Two jobs feed this loop: niri's events and a clock. Job 0 is this thread.
    job spawn {
        ^$niri msg --json event-stream | lines | each {|line| {kind: "event", line: $line} | job send 0 }
        {kind: "end"} | job send 0
    }
    job spawn {
        loop {
            sleep $interval
            {kind: "tick"} | job send 0
        }
    }
    loop {
        let msg = (job recv)
        if $msg.kind == "end" {
            error make {msg: "motion-focus: niri's event stream ended"}
        }
        if $msg.kind == "tick" {
            let now = (keyd-instance $socket)
            if $now != $instance {
                # A new keyd has none of the runtime bindings.
                $instance = $now
                $applied = "unset"
            }
            if $applied != "unset" or $now == "" {
                continue
            }
        } else if not (($msg.line | from json | columns | first) in $FOCUS_EVENTS) {
            continue
        }
        let w = (focused-window $niri)
        if $w.id != $window {
            if (clear-layers $keyd $timeout $dry_run) {
                # The reload dropped the program's bindings.
                $applied = "unset"
            }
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
