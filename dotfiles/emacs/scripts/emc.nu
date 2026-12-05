#!/usr/bin/env -S nu --no-config-file
# Portable, on-demand client for a dedicated daemon. Bootstrap separately.
# Environment: EMACS, EMACSCLIENT, EMC_CONFIG_DIR, EMC_SERVER_NAME.

def executable-exists [name: string]: nothing -> bool {
    if ($name | str contains "/") {
        (^test -x $name | complete | get exit_code) == 0
    } else {
        (which $name | is-not-empty)
    }
}

def emc-config-dir []: nothing -> string {
    let explicit = ($env | get -o EMC_CONFIG_DIR | default "")
    if $explicit != "" { return $explicit }
    let xdg = ($env | get -o XDG_CONFIG_HOME | default "")
    let base = (if $xdg != "" { $xdg } else { $"($env.HOME)/.config" })
    $base | path join "emacs"
}

def --wrapped main [...argv: string] {
    let emacs = ($env | get -o EMACS | default "emacs")
    let client = ($env | get -o EMACSCLIENT | default "emacsclient")
    let config = (emc-config-dir)
    let server = ($env | get -o EMC_SERVER_NAME | default "emc")

    for executable in [$emacs $client] {
        if not (executable-exists $executable) {
            print -e $"emc: executable not found: ($executable)"
            exit 1
        }
    }
    let init = ($config | path join "init.el")
    if (^test -r $init | complete | get exit_code) != 0 {
        print -e $"emc: configuration not found: ($init)"
        exit 1
    }

    # Terminal editing is the default even on a desktop and when files are given.
    # Preserve explicit GUI/control operations and options with separate values.
    mut frontend = "tty"
    mut explicit = false
    mut skip = false
    mut no_wait = false
    for argument in $argv {
        if $skip {
            $skip = false
            continue
        }
        if $argument == "--" { break }
        if $argument in ["-s" "--socket-name" "-f" "--server-file" "-a" "--alternate-editor"] {
            $skip = true
        } else if $argument in ["-c" "--create-frame" "-r" "--reuse-frame"] {
            $frontend = "gui"
            $explicit = true
        } else if $argument in ["-d" "--display"] {
            $frontend = "gui"
            $explicit = true
            $skip = true
        } else if ($argument | str starts-with "--display=") {
            $frontend = "gui"
            $explicit = true
        } else if $argument in ["-t" "--tty"] {
            $frontend = "tty"
            $explicit = true
        } else if $argument in ["-e" "--eval"] {
            $frontend = "control"
            $explicit = true
            $skip = true
        } else if ($argument | str starts-with "--eval=") {
            $frontend = "control"
            $explicit = true
        } else if $argument in ["-n" "--no-wait"] {
            $no_wait = true
        } else if $argument in ["-h" "--help" "-V" "--version"] {
            ^$client $"--socket-name=($server)" --alternate-editor=false ...$argv
            exit 0
        }
    }

    mut args = $argv
    if not $explicit { $args = (["--tty"] ++ $args) }
    if ($frontend == "tty") and $no_wait {
        print -e "emc: TTY clients must wait; use --create-frame with --no-wait"
        exit 1
    }

    # Never let emacsclient spawn an unconfigured fallback editor. Do not restart an existing daemon
    # automatically: that could discard buffers or busy work.
    let alive = ((^$client $"--socket-name=($server)" --timeout=5 --alternate-editor=false --eval t | complete | get exit_code) == 0)
    if not $alive {
        try {
            ^$emacs $"--init-directory=($config)" $"--daemon=($server)"
        } catch {
            print -e "emc: daemon unavailable; run scripts/bootstrap.el first and check startup errors"
            exit 1
        }
    }
    ^$client $"--socket-name=($server)" --alternate-editor=false ...$args
}
