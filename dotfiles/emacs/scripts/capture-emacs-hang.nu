#!/usr/bin/env -S nu --no-config-file
# Capture where a stuck Emacs daemon is blocked.
#
# Run this while "systemctl --user status emacs" shows "deactivating (stop-sigterm)" or "(final-sigterm)".
# It records each thread's kernel wait channel and current syscall, then tries a gdb backtrace. Output goes
# to ~/.cache/emacs/diagnostics/.
#
# gdb needs ptrace access to the daemon. With kernel.yama.ptrace_scope=1 (the default here), that fails for a
# normal user because systemd started the daemon. For the backtrace, run "sudo sysctl kernel.yama.ptrace_scope=0",
# run this script as your user, then restore the value to 1. The thread wait-channel section works without either.
# Do not run the script itself under sudo: it reads the --user systemd unit.

def read-or-empty [path: string]: nothing -> string {
    try { open --raw $path | str trim } catch { "" }
}

def main [unit: string = "emacs"] {
    let pid = (^systemctl --user show -p MainPID --value $unit | complete | get stdout | str trim)
    let state = (^systemctl --user show -p ActiveState,SubState --value $unit | complete | get stdout | str replace -a "\n" " ")
    if ($pid == "") or ($pid == "0") {
        print -e ("No running main process for " + $unit + " (state: " + $state + ")")
        exit 1
    }

    let out_dir = ($env.HOME | path join ".cache" "emacs" "diagnostics")
    mkdir $out_dir
    let stamp = (date now | format date "%Y%m%dT%H%M%S")
    let now_iso = (date now | format date "%Y-%m-%dT%H:%M:%S%:z")
    let out = ($out_dir | path join $"hang-($stamp).txt")

    mut report = [$"time: ($now_iso)" $"unit: ($unit)  pid: ($pid)  state: ($state)" ""]
    let status = (^systemctl --user status $unit --no-pager | complete)
    $report = ($report ++ (($status.stdout + $status.stderr) | lines | first 15) ++ [""])
    $report = ($report ++ ["=== threads: tid name state wchan syscall"])
    for task in (glob $"/proc/($pid)/task/*" | sort) {
        let tid = ($task | path basename)
        let tstate = (read-or-empty ($task | path join "status") | lines | where {|l| $l starts-with "State" } | get -o 0 | default "" | split row -r '\s+' | get -o 1 | default "")
        let comm = (read-or-empty ($task | path join "comm"))
        let wchan = (read-or-empty ($task | path join "wchan"))
        let sysc = ((read-or-empty ($task | path join "syscall")) | split row " " | get -o 0 | default "")
        let wchan_shown = (if $wchan == "" { "?" } else { $wchan })
        let sysc_shown = (if $sysc == "" { "?" } else { $sysc })
        $report = ($report ++ [$"($tid) ($comm) state=($tstate) wchan=($wchan_shown) syscall=($sysc_shown)"])
    }
    $report = ($report ++ ["" "=== gdb backtrace (needs ptrace access; see header)"])
    if (which gdb | is-empty) {
        $report = ($report ++ ["gdb not found in PATH"])
    } else {
        let g = (^gdb -p $pid -batch -nx -ex "set pagination off" -ex "thread apply all bt 25" -ex "detach" | complete)
        $report = ($report ++ (($g.stdout + $g.stderr) | lines | first 600))
    }
    (($report | str join "\n") + "\n") | save -f --raw $out
    print $"Wrote ($out)"
}
