#!/usr/bin/env -S nu --no-config-file
# The one entry point for locking the session. swayidle's lock and before-sleep events, the 300-second idle timeout,
# Mod+Escape, and the lid switch (through swayidle's lock event) all run this. The @quickshell@, @lockConfig@,
# @relay@, @systemctl@, @systemd-run@ and @loginctl@ paths are filled in by Nix.
# Before the screen locks, the saved card PIN is reset, so the first PIN request after unlocking is typed by hand.
# If the PIN service does not answer the reset, it is restarted. The screen locks in either case.
#
# quickshell-lock stays in the foreground until the session is unlocked and has no "locked" notification, but swayidle
# runs with -w and waits for this script, so it is started as its own transient user unit (it also survives a restart of
# swayidle.service) and the script waits for niri to confirm the lock instead. niri sets the logind LockedHint of the
# session only once every output shows a lock surface. That is what keeps the lock in place before the machine sleeps.
# The wait is bounded, so a lock screen that never locks cannot hold off sleep. If the lock screen died while locked,
# niri stays locked and accepts the new one this script starts.

# The graphical session that niri sets the LockedHint on.
def session-id [] {
    let id = ($env.XDG_SESSION_ID? | default "")
    if $id != "" {
        $id
    } else {
        ^@loginctl@ show-user $env.USER --property=Display --value | str trim
    }
}

# True once logind reports the session as locked, false after about five seconds, which is how long logind
# keeps the machine from sleeping for a delay inhibitor such as swayidle.
def wait-locked [session: string] {
    for _ in 1..25 {
        let hint = (^@loginctl@ show-session $session --property=LockedHint --value | complete)
        if ($hint.stdout | str trim) == "yes" {
            return true
        }
        sleep 200ms
    }
    false
}

def main [] {
    let reset = (^timeout 2 @relay@ reset | complete)
    if $reset.exit_code != 0 {
        ^@systemctl@ --user restart yubikey-pin-relay.service | complete | ignore
    }
    # A second lock instance would only ask the compositor for a lock that is already taken and exit.
    let running = (^@systemctl@ --user --quiet is-active quickshell-lock.service | complete)
    if $running.exit_code != 0 {
        ^@systemd-run@ --user --collect --quiet --unit=quickshell-lock --setenv=WAYLAND_DISPLAY @quickshell@ -p @lockConfig@ | complete | ignore
    }
    let session = (session-id)
    if $session == "" or not (wait-locked $session) {
        print --stderr "lock-screen: niri did not report the session as locked in time"
    }
}
