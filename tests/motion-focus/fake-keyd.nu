#!/usr/bin/env nu
# A stand-in for keyd in tests/motion-focus/run.nu. FAKE_DIR holds its state: binds fail while the file "fail"
# holds a count above zero, and each accepted bind is logged to "log" with the table's first line.
def --wrapped main [...args] {
    let dir = $env.FAKE_DIR
    let cmd = ($args | first)
    if $cmd == "listen" {
        print "/main"
        return
    }
    if $cmd == "bind" {
        let fail = ($dir | path join fail)
        let left = (if ($fail | path exists) { open --raw $fail | str trim | into int } else { 0 })
        if $left > 0 {
            ($left - 1) | into string | save -f $fail
            print -e "ERROR: Failed to connect to the socket"
            exit 1
        }
        let first = ($args | skip 2 | get -o 0 | default "none")
        $"bind ($first)\n" | save -a ($dir | path join log)
        return
    }
    $"($cmd)\n" | save -a ($dir | path join log)
}
