#!/usr/bin/env nu
# Sets the ASUS power profile and shows the result as a notification (waybar on-click).
def main [profile: string] {
    let set = (^asusctl profile set $profile | complete)
    if $set.exit_code != 0 {
        ^notify-send -a Waybar -u critical "Power profile" $"Failed to set ($profile)"
        exit 1
    }
    let now = (^asusctl profile get | complete | get stdout | lines | first | default "")
    ^notify-send -a Waybar -i battery "Power profile" $now
}
