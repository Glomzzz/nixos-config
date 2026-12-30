#!/usr/bin/env -S nu --no-config-file
# Specification tests for the saved-PIN service (plans/pinentry-service-design.md, sections 6 to 9).
# The Python original has no service, so these fail on it by design; they run against the Rust binary.
#
#   nu tests/yubikey-pin/spec.nu [--bin yubikey-pin-relay]
#
# CLI contract under test:
#   yubikey-pin-relay serve --card-serial S --pin-file F --usb-root U   socket from LISTEN_FDS, state under XDG_RUNTIME_DIR
#   yubikey-pin-relay pinentry --fallback FB                            client; Assuan on stdin and stdout
#   yubikey-pin-relay reset                                             lock hook; exit 0 on success
# Prints case names and booleans only.

def main [--bin: string = ""] {
    let repo = ($env.FILE_PWD | path join ../.. | path expand)
    let exe = (if $bin == "" { $env.FILE_PWD | path join ../../pkgs/by-name/yubikey-pin-relay/target/debug/yubikey-pin-relay | path expand } else { $bin })
    let fake = ($env.FILE_PWD | path join fixtures fake-pinentry | path expand)
    let work = (^mktemp -d | str trim)
    let specs = [
        {name: "reset-then-manual", run: {|c| spec-reset-then-manual $c}},
        {name: "reset-keeps-attempt-bytes", run: {|c| spec-reset-keeps-attempt $c}},
        {name: "fresh-reset-manual", run: {|c| spec-fresh-reset-manual $c}},
        {name: "restart-needs-manual", run: {|c| spec-restart-needs-manual $c}},
        {name: "confirm-mismatch-stays-locked", run: {|c| spec-confirm-mismatch $c}},
        {name: "confirm-match-reenables", run: {|c| spec-confirm-match $c}},
        {name: "service-down-qt-without-pin-file", run: {|c| spec-service-down $c}},
        {name: "lock-resets-before-quickshell-lock", run: {|c| spec-lock-order $c}},
        {name: "lock-reset-failure-restarts-then-locks", run: {|c| spec-lock-failure $c}},
        {name: "lock-does-not-start-a-second-quickshell-lock", run: {|c| spec-lock-running $c}},
        {name: "lock-entry-covers-all-triggers", run: {|c| spec-entry-coverage $c}},
    ]
    let results = ($specs | each {|s|
        let ctx = (case-ctx $exe $work $s.name $repo $fake)
        let problems = (try { do $s.run $ctx } catch {|e| [$"error: ($e.msg)"]})
        stop-service $ctx null
        {name: $s.name, problems: $problems}
    })
    let failed = ($results | where {|r| $r.problems | is-not-empty})
    for r in $results {
        if ($r.problems | is-empty) {
            print $"ok    ($r.name)"
        } else {
            print $"FAIL  ($r.name): ($r.problems | str join '; ')"
        }
    }
    print $"($results | length) specs, ($failed | length) failed"
    ^rm -rf $work
    if ($failed | is-not-empty) {
        exit 1
    }
}

def case-ctx [bin: string, work: string, name: string, repo: string, fake: string] {
    let base = ($work | path join $name)
    let rt = ($base | path join runtime)
    let yp = ($rt | path join yubikey-pin)
    let usb = ($base | path join usb)
    let pin = ($base | path join secret openpgp-user-pin)
    ^mkdir -p $yp ($pin | path dirname)
    ^chmod 700 $rt $yp
    "123456" | save --force --raw $pin
    ^chmod 400 $pin
    usb-device $usb "1-2" "2"
    {
        bin: $bin,
        repo: $repo,
        fake: $fake,
        serial: "12345678",
        base: $base,
        rt: $rt,
        yp: $yp,
        usb: $usb,
        pin: $pin,
        sock: ($yp | path join relay.sock),
        attempt: ($yp | path join attempt.json),
    }
}

def usb-device [usb: string, name: string, devnum: string] {
    let dir = ($usb | path join $name)
    ^mkdir -p $dir
    ("1050" + (char nl)) | save --force --raw ($dir | path join idVendor)
    ("1" + (char nl)) | save --force --raw ($dir | path join busnum)
    ($devnum + (char nl)) | save --force --raw ($dir | path join devnum)
}

def get-pin-text [counter: string] {
    let desc = $"Please unlock the card%0A%0ANumber: 1234 5678%0AHolder: Glom%0ACounter: ($counter)"
    ([$"SETDESC ($desc)", "SETPROMPT PIN", "SETKEYINFO --clear", "GETPIN", "BYE"] | str join (char nl)) + (char nl)
}

# One Assuan session. `saved` means the PIN was answered without asking the Qt fallback.
def client [ctx: record, log: string, text: string, qt: string] {
    let bin = $ctx.bin
    "" | save --force --raw $log
    let res = (with-env {XDG_RUNTIME_DIR: $ctx.rt, FAKE_PINENTRY_LOG: $log, FAKE_QT_PIN: $qt} {
        $text | ^$bin pinentry --fallback $ctx.fake | complete
    })
    let forwarded = (open --raw $log | lines | where {|l| $l == "GETPIN"} | length)
    {exit: $res.exit_code, stdout: ($res.stdout | into string), forwarded: $forwarded, saved: ($forwarded == 0)}
}

def reset [ctx: record] {
    let bin = $ctx.bin
    (with-env {XDG_RUNTIME_DIR: $ctx.rt} { ^$bin reset | complete }).exit_code
}

def start-service [ctx: record] {
    let bin = $ctx.bin
    let sock = $ctx.sock
    let serial = $ctx.serial
    let pin = $ctx.pin
    let usb = $ctx.usb
    let rt = $ctx.rt
    let id = (job spawn {
        with-env {XDG_RUNTIME_DIR: $rt} {
            ^systemd-socket-activate --listen $sock $bin serve --card-serial $serial --pin-file $pin --usb-root $usb --runtime-dir $rt
        }
    })
    for i in 1..50 {
        if ($sock | path exists) { break }
        sleep 100ms
    }
    $id
}

# Ends the service and its socket so the next start gets a clean listener. Its state file stays.
def stop-service [ctx: record, id: any] {
    if $id != null {
        try { job kill $id }
    }
    ^pkill -f $ctx.sock | complete | ignore
    ^pkill -f $ctx.pin | complete | ignore
    ^rm -f $ctx.sock
    sleep 200ms
}

def recorder [path: string, name: string, code: int] {
    $"#!/bin/sh\nprintf '%s %s\\n' '($name)' \"$*\" >> \"$LOCK_CALLS\"\nexit ($code)\n" | save --force --raw $path
    ^chmod +x $path
}

# Stands in for loginctl: the first LockedHint query answers "no" and later ones "yes", so the script has to wait.
def loginctl-recorder [path: string] {
    [
        "#!/bin/sh"
        "printf 'loginctl %s\\n' \"$*\" >> \"$LOCK_CALLS\""
        "n=$(cat \"$LOCK_CALLS.n\" 2>/dev/null || echo 0)"
        "n=$((n + 1))"
        "echo $n > \"$LOCK_CALLS.n\""
        "if [ \"$n\" -ge 2 ]; then echo yes; else echo no; fi"
        ""
    ] | str join "\n" | save --force --raw $path
    ^chmod +x $path
}

# Stands in for systemctl: answers is-active queries for quickshell-lock.service with is_active_exit, and exits 0
# for other calls (such as restarting yubikey-pin-relay.service).
def systemctl-recorder [path: string, is_active_exit: int] {
    [
        "#!/bin/sh"
        "printf 'systemctl %s\\n' \"$*\" >> \"$LOCK_CALLS\""
        "if [ \"$1\" = \"--user\" ] && [ \"$2\" = \"--quiet\" ] && [ \"$3\" = \"is-active\" ] && [ \"$4\" = \"quickshell-lock.service\" ]; then"
        $"    exit ($is_active_exit)"
        "fi"
        "exit 0"
        ""
    ] | str join "\n" | save --force --raw $path
    ^chmod +x $path
}

# Runs a copy of lock-screen.nu whose @...@ paths point at recorders; returns the calls in order, with the
# recorder directory shown as <dir>. is_active_exit 0 means that quickshell-lock.service is already running.
def lock-calls [ctx: record, relay_exit: int, is_active_exit: int] {
    let dir = ($ctx.base | path join lock)
    ^mkdir -p $dir
    let calls = ($dir | path join calls.log)
    "" | save --force --raw $calls
    rm --force $"($calls).n"
    let relay = ($dir | path join relay)
    let quickshell = ($dir | path join quickshell)
    let lock_config = ($dir | path join lock-shell.qml)
    let systemctl = ($dir | path join systemctl)
    let systemd_run = ($dir | path join systemd-run)
    let loginctl = ($dir | path join loginctl)
    recorder $relay "relay" $relay_exit
    recorder $quickshell "quickshell" 0
    systemctl-recorder $systemctl $is_active_exit
    recorder $systemd_run "systemd-run" 0
    loginctl-recorder $loginctl
    let script = ($dir | path join lock-screen.nu)
    open --raw ($ctx.repo | path join modules/home/desktop/niri/lock-screen.nu)
    | str replace --all "@quickshell@" $quickshell
    | str replace --all "@lockConfig@" $lock_config
    | str replace --all "@relay@" $relay
    | str replace --all "@systemctl@" $systemctl
    | str replace --all "@systemd-run@" $systemd_run
    | str replace --all "@loginctl@" $loginctl
    | save --force --raw $script
    # Run the copy with the running nu instead of its shebang: the Nix sandbox has no /usr/bin/env.
    with-env {LOCK_CALLS: $calls, XDG_SESSION_ID: "7", USER: "tester"} { ^$nu.current-exe --no-config-file $script | complete } | ignore
    open --raw $calls | lines | each {|l| $l | str replace --all $dir "<dir>" }
}

def spec-reset-then-manual [ctx: record] {
    let id = (start-service $ctx)
    let armed = (client $ctx ($ctx.base | path join armed.log) (get-pin-text "5") "QTPIN")
    let rc = (reset $ctx)
    let manual = (client $ctx ($ctx.base | path join manual.log) (get-pin-text "6") "QTPIN")
    stop-service $ctx $id
    [
        (if not $armed.saved { "precondition: first request was not saved" } else { null }),
        (if $rc != 0 { "reset did not exit 0" } else { null }),
        (if $manual.saved { "PIN was still saved after reset" } else { null }),
    ] | compact
}

def spec-reset-keeps-attempt [ctx: record] {
    let id = (start-service $ctx)
    let armed = (client $ctx ($ctx.base | path join armed.log) (get-pin-text "5") "QTPIN")
    let before = (open --raw $ctx.attempt | into string)
    let rc = (reset $ctx)
    let after = (open --raw $ctx.attempt | into string)
    stop-service $ctx $id
    [
        (if not $armed.saved { "precondition: first request was not saved" } else { null }),
        (if $rc != 0 { "reset did not exit 0" } else { null }),
        (if $before != $after { "attempt.json changed across reset" } else { null }),
    ] | compact
}

def spec-fresh-reset-manual [ctx: record] {
    let id = (start-service $ctx)
    let rc = (reset $ctx)
    let first = (client $ctx ($ctx.base | path join first.log) (get-pin-text "5") "QTPIN")
    stop-service $ctx $id
    [
        (if $rc != 0 { "reset from fresh did not exit 0" } else { null }),
        (if $first.saved { "first request after a fresh reset was auto-submitted" } else { null }),
    ] | compact
}

def spec-restart-needs-manual [ctx: record] {
    let id = (start-service $ctx)
    let armed = (client $ctx ($ctx.base | path join armed.log) (get-pin-text "5") "QTPIN")
    stop-service $ctx $id
    let id2 = (start-service $ctx)
    let after = (client $ctx ($ctx.base | path join after.log) (get-pin-text "6") "QTPIN")
    stop-service $ctx $id2
    [
        (if not $armed.saved { "precondition: first request was not saved" } else { null }),
        (if $after.saved { "after a service restart the PIN was auto-submitted without a manual entry" } else { null }),
    ] | compact
}

def spec-confirm-mismatch [ctx: record] {
    let id = (start-service $ctx)
    let armed = (client $ctx ($ctx.base | path join armed.log) (get-pin-text "5") "QTPIN")
    let rc = (reset $ctx)
    let first = (client $ctx ($ctx.base | path join first.log) (get-pin-text "6") "654321")
    let second = (client $ctx ($ctx.base | path join second.log) (get-pin-text "7") "654321")
    stop-service $ctx $id
    [
        (if not $armed.saved { "precondition: first request was not saved" } else { null }),
        (if $rc != 0 { "reset did not exit 0" } else { null }),
        (if $first.saved { "manual request was answered with the saved PIN" } else { null }),
        (if $second.saved { "a mismatched manual PIN re-enabled the saved PIN" } else { null }),
    ] | compact
}

def spec-confirm-match [ctx: record] {
    let id = (start-service $ctx)
    let armed = (client $ctx ($ctx.base | path join armed.log) (get-pin-text "5") "QTPIN")
    let rc = (reset $ctx)
    let first = (client $ctx ($ctx.base | path join first.log) (get-pin-text "6") "123456")
    let second = (client $ctx ($ctx.base | path join second.log) (get-pin-text "7") "654321")
    stop-service $ctx $id
    [
        (if not $armed.saved { "precondition: first request was not saved" } else { null }),
        (if $rc != 0 { "reset did not exit 0" } else { null }),
        (if $first.saved { "manual request was answered with the saved PIN" } else { null }),
        (if not $second.saved { "a matching manual PIN did not re-enable the saved PIN" } else { null }),
    ] | compact
}

# With no socket the client must use Qt and must never open the PIN file.
def spec-service-down [ctx: record] {
    let bin = $ctx.bin
    let fake = $ctx.fake
    let trace = ($ctx.base | path join trace.log)
    let calls = ($ctx.base | path join down.log)
    "" | save --force --raw $calls
    let res = (with-env {XDG_RUNTIME_DIR: $ctx.rt, FAKE_PINENTRY_LOG: $calls, FAKE_QT_PIN: "QTPIN"} {
        (get-pin-text "5") | ^strace -f -e trace=openat -o $trace $bin pinentry --fallback $fake | complete
    })
    let forwarded = (open --raw $calls | lines | where {|l| $l == "GETPIN"} | length)
    let opened = (open --raw $trace | lines | where {|l| $l | str contains "openpgp-user-pin"} | length)
    [
        (if $res.exit_code != 0 { "client exited non-zero without a service" } else { null }),
        (if $forwarded != 1 { "client did not fall back to Qt without a service" } else { null }),
        (if $opened > 0 { "client opened the PIN file without a service" } else { null }),
    ] | compact
}

# What a lock does once the reset is done: check for an active quickshell-lock unit, start one as its own user unit,
# then ask logind twice until niri reports the session as locked.
def lock-tail [] {
    [
        "systemctl --user --quiet is-active quickshell-lock.service",
        "systemd-run --user --collect --quiet --unit=quickshell-lock --setenv=WAYLAND_DISPLAY <dir>/quickshell -p <dir>/lock-shell.qml",
        "loginctl show-session 7 --property=LockedHint --value",
        "loginctl show-session 7 --property=LockedHint --value",
    ]
}

def spec-lock-order [ctx: record] {
    let calls = (lock-calls $ctx 0 1)
    [
        (if $calls != (["relay reset"] | append (lock-tail)) { "lock did not reset the saved PIN before quickshell-lock, or did not wait for the lock" } else { null }),
    ] | compact
}

def spec-lock-failure [ctx: record] {
    let calls = (lock-calls $ctx 2 1)
    [
        (if $calls != (["relay reset", "systemctl --user restart yubikey-pin-relay.service"] | append (lock-tail)) { "failed reset did not restart the service before locking" } else { null }),
    ] | compact
}

def spec-lock-running [ctx: record] {
    let calls = (lock-calls $ctx 0 0)
    [
        (if ($calls | any {|l| $l | str starts-with "systemd-run" }) { "lock started a second quickshell-lock while one was running" } else { null }),
        (if ($calls | where {|l| $l | str starts-with "loginctl" } | is-empty) { "lock did not wait for niri to report the lock" } else { null }),
    ] | compact
}

def spec-entry-coverage [ctx: record] {
    let niri = (open --raw ($ctx.repo | path join dotfiles/niri/config.kdl))
    let control_center = (open --raw ($ctx.repo | path join dotfiles/quickshell/components/ControlCenter.qml))
    let power_overlay = (open --raw ($ctx.repo | path join dotfiles/quickshell/components/PowerOverlay.qml))
    let lock = (open --raw ($ctx.repo | path join modules/home/desktop/niri/lock.nix))
    [
        (if not ($niri | str contains 'spawn "lock-screen"') { "Mod+Escape does not start lock-screen" } else { null }),
        (if (($niri | str contains "quickshell-lock") or ($niri | str contains "lock/shell.qml")) { "niri config starts quickshell-lock directly" } else { null }),
        (if not ($control_center | str contains '"lock-screen"') { "quickshell lock action does not start lock-screen" } else { null }),
        (if (($control_center | str contains "quickshell-lock") or ($control_center | str contains "lock/shell.qml")) { "quickshell control center starts quickshell-lock directly" } else { null }),
        (if not ($power_overlay | str contains '"lock-screen"') { "power overlay lock action does not start lock-screen" } else { null }),
        (if (($power_overlay | str contains "quickshell-lock") or ($power_overlay | str contains "lock/shell.qml")) { "power overlay starts quickshell-lock directly" } else { null }),
        (if not ($lock | str contains "lockScreen}/bin/lock-screen") { "swayidle does not start lock-screen" } else { null }),
    ] | compact
}
