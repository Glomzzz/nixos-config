#!/usr/bin/env nu
# Toggles the idle-lock inhibitor (waybar on-click): stops the running one, or starts one as a user unit.
def main [] {
    let unit = "waybar-prevent-lock"
    let active = ((^systemctl --user --quiet is-active $"($unit).service" | complete | get exit_code) == 0)
    if $active {
        ^systemctl --user stop $"($unit).service"
        ^notify-send -a Waybar -i battery "Prevent lock" "Off - idle locking restored"
    } else {
        ^systemd-run --user $"--unit=($unit)" "--description=Waybar prevent lock" systemd-inhibit --what=idle --who=Waybar "--why=Prevent lock" sleep infinity
        ^notify-send -a Waybar -i battery "Prevent lock" "On - screen will not lock"
    }
}
