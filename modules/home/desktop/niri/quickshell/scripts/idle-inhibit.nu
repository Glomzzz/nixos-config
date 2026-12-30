#!/usr/bin/env nu
# Toggles or reports the idle-lock inhibitor user unit (Quickshell control center).
# Pass `status` to print `active` or `inactive` without changing state.
def main [action?: string] {
    let unit = "quickshell-prevent-lock"
    let active = ((^systemctl --user --quiet is-active $"($unit).service" | complete | get exit_code) == 0)
    if $action == "status" {
        print (if $active { "active" } else { "inactive" })
        return
    }
    if ($action != null) and ($action != "toggle") {
        print -e "usage: shell-idle-inhibit [toggle|status]"
        exit 2
    }
    if $active {
        ^systemctl --user stop $"($unit).service"
        ^notify-send -a Quickshell -i battery "Prevent lock" "Off - idle locking restored"
    } else {
        ^systemd-run --user $"--unit=($unit)" "--description=Quickshell prevent lock" systemd-inhibit --what=idle --who=Quickshell "--why=Prevent lock" sleep infinity
        ^notify-send -a Quickshell -i battery "Prevent lock" "On - screen will not lock"
    }
}
