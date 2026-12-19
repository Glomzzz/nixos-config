#!/usr/bin/env -S nu --no-config-file
# Focus an existing niri window matching an app_id or title regex; otherwise spawn a command.
# The Nix wrapper puts niri on PATH.
#
# Usage:
#   niri-run-or-raise --app-id '^firefox$' -- firefox
#   niri-run-or-raise --app-id '^emacs$' --title '^Notes' -- emc --create-frame --no-wait
#   niri-run-or-raise --dry-run --app-id '^kitty$' -- kitty

def main [
    --app-id: string = ""
    --title: string = ""
    --dry-run
    ...command: string
] {
    if ($app_id == "" and $title == "") {
        print -e "niri-run-or-raise: at least one of --app-id or --title is required"
        exit 2
    }
    let raw = (^niri msg --json windows | complete)
    if $raw.exit_code != 0 {
        print -e $"niri-run-or-raise: niri msg failed: ($raw.stderr | str trim)"
        exit 1
    }
    let parsed = (try { $raw.stdout | from json } catch { [] })
    let windows = (if ($parsed == null) { [] } else { $parsed })
    let matches = ($windows
        | where {|w| ($app_id == "") or (($w.app_id? | default "") =~ $app_id) }
        | where {|w| ($title == "") or (($w.title? | default "") =~ $title) })
    if ($matches | is-not-empty) {
        let target = ($matches | first)
        if $dry_run {
            print $"focus ($target.id) ($target.app_id) ($target.title)"
        } else {
            ^niri msg action focus-window --id ($target.id | into string) | complete | ignore
        }
        return
    }
    if ($command | is-empty) {
        print -e "niri-run-or-raise: no matching window and no command given"
        exit 1
    }
    if $dry_run {
        print $"spawn ($command | str join ' ')"
    } else {
        ^niri msg action spawn -- ...$command | complete | ignore
    }
}
