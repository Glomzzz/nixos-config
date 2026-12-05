#!/usr/bin/env -S nu --no-config-file
# Exercise launcher arguments without starting or restarting a real daemon.

def check [ok: bool, message: string] {
    if not $ok {
        error make {msg: $message}
    }
}

def run-tests [root: string, scratch: string] {
    let config = ($scratch | path join "config with spaces")
    let log = ($scratch | path join "log")
    let alive = ($scratch | path join "alive")
    let emc = ($root | path join "scripts" "emc.nu")
    mkdir $config
    "" | save -f ($config | path join "init.el")
    let file = ($scratch | path join "file with spaces.tsx")
    let envs = {EMC_CONFIG_DIR: $config, EMC_SERVER_NAME: "test-emc", EMACS: ($scratch | path join "emacs"), EMACSCLIENT: ($scratch | path join "emacsclient"), EMC_TEST_LOG: $log, EMC_TEST_ALIVE: $alive}
    cp ($root | path join "tests" "fixtures" "fake-emacs") ($scratch | path join "emacs")
    cp ($root | path join "tests" "fixtures" "fake-emacsclient") ($scratch | path join "emacsclient")
    ^chmod +x ($scratch | path join "emacs") ($scratch | path join "emacsclient")

    let logged = {|| open --raw $log | lines }
    let has = {|line: string| (do $logged) | any {|l| $l == $line } }
    let clear_log = {|| "" | save -f --raw $log }


    # First launch, file names with spaces, and no implicit fallback editor.
    let first = (with-env $envs { ^$emc $file | complete })
    check (($first.exit_code == 0)) $"first launch failed: ($first.stderr)"
    check (do $has $"<--init-directory=($config)>") "missing init-directory"
    check (do $has "<--daemon=test-emc>") "missing daemon"
    check (do $has $"<($file)>") "file name with spaces not forwarded"
    check (do $has "<--socket-name=test-emc>") "missing socket"
    check (do $has "<--alternate-editor=false>") "missing alternate-editor=false"
    check (do $has "<--tty>") "missing --tty"

    # Desktop environment variables must not change the default frontend.
    for display in ["headless" "x11" "wayland"] {
        do $clear_log
        let env_change = (match $display {
            "headless" => {DISPLAY: "", WAYLAND_DISPLAY: ""}
            "x11" => {DISPLAY: ":1", WAYLAND_DISPLAY: ""}
            _ => {DISPLAY: "", WAYLAND_DISPLAY: "wayland-1"}
        })
        let r = (with-env ($envs | merge $env_change) { ^$emc | complete })
        check ($r.exit_code == 0) $"display ($display) failed"
        check (not (do $has "emacs")) $"display ($display) started a daemon"
        check (do $has "<--tty>") $"display ($display) lost --tty"
        check (not (do $has "<--create-frame>")) $"display ($display) changed frontend"
    }

    # Explicit GUI requests remain asynchronous when requested.
    do $clear_log
    let gui = (with-env $envs { ^$emc --create-frame --no-wait $file | complete })
    check ($gui.exit_code == 0) "create-frame --no-wait failed"
    check (do $has "<--create-frame>") "missing create-frame"
    check (do $has "<--no-wait>") "missing no-wait"
    check (not (do $has "<--tty>")) "gui request kept --tty"
    do $clear_log
    let gui2 = (with-env $envs { ^$emc -c ($scratch | path join "gui.txt") | complete })
    check ($gui2.exit_code == 0) "-c failed"
    check (do $has "<-c>") "missing -c"
    check (not (do $has "<--tty>")) "-c kept --tty"

    # Control requests are not turned into interactive terminal sessions.
    do $clear_log
    let ev = (with-env $envs { ^$emc --eval "(+ 1 2)" | complete })
    check ($ev.exit_code == 0) "--eval failed"
    check (do $has "<(+ 1 2)>") "--eval argument missing"
    check (not (do $has "<--tty>")) "--eval kept --tty"
    do $clear_log
    let help = (with-env $envs { ^$emc --help | complete })
    check ($help.exit_code == 0) "--help failed"
    check (do $has "<--help>") "--help missing"
    check (not (do $has "<--eval>")) "--help added --eval"
    check (not (do $has "emacs")) "--help started a daemon"
    do $clear_log
    let version = (with-env $envs { ^$emc --version | complete })
    check ($version.exit_code == 0) "--version failed"
    check (do $has "<--version>") "--version missing"
    check (not (do $has "<--eval>")) "--version added --eval"

    # A value resembling an option is not a frontend request; -- ends options.
    do $clear_log
    let value = (with-env $envs { ^$emc --socket-name --eval ($scratch | path join "file.txt") | complete })
    check ($value.exit_code == 0) "socket-name value case failed"
    check (do $has "<--tty>") "socket-name value was treated as a frontend"
    do $clear_log
    let dashdash = (with-env $envs { ^$emc -- --create-frame | complete })
    check ($dashdash.exit_code == 0) "-- case failed"
    check (do $has "<--tty>") "-- case lost --tty"
    check (do $has "<-->") "-- not forwarded"

    # Detaching a terminal client would immediately tear down its terminal.
    do $clear_log
    let nowait = (with-env $envs { ^$emc --no-wait ($scratch | path join "file.txt") | complete })
    check ($nowait.exit_code != 0) "--no-wait with a TTY client was accepted"
    check ((open --raw $log | str trim) == "") "--no-wait reached the client"

    rm ($config | path join "init.el")
    let missing = (with-env $envs { ^$emc | complete })
    check ($missing.exit_code != 0) "missing config was accepted"
    print "Launcher tests passed"
}

def main [] {
    let root = ($env.CURRENT_FILE | path dirname | path join ".." | path expand)
    let scratch = (^mktemp -d | str trim)
    try {
        run-tests $root $scratch
    } catch {|err|
        ^rm -rf $scratch
        print -e $err.msg
        exit 1
    }
    ^rm -rf $scratch
}
