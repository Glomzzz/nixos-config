#!/usr/bin/env -S nu --no-config-file
# Differential tests for the saved-PIN relay (plans/pinentry-service-design.md, section 10).
# The Python original was deleted after the port. golden.json is its recorded output, so --impl python
# needs pinentry.py from git history.
#
#   nu tests/yubikey-pin/run.nu --impl python --record   write golden.json from the Python original
#   nu tests/yubikey-pin/run.nu --impl python            check the Python original against golden.json
#   nu tests/yubikey-pin/run.nu --impl rust --bin <relay> check the Rust client and service against golden.json
#
# `nix build .#checks.x86_64-linux.yubikey-pin` runs this (with --impl rust) and spec.nu in the Nix sandbox.
#   nu tests/yubikey-pin/run.nu --only <case>            run one case (no golden write)
#
# Prints case names and booleans only. Fixture PINs are test values; nothing secret is printed.

def main [--impl: string = "python", --record, --only: string = "", --bin: string = ""] {
    if $impl != "python" and $impl != "rust" {
        error make {msg: "--impl must be python or rust"}
    }
    if $record and $only != "" {
        error make {msg: "--record writes every case; drop --only"}
    }
    let ctx = {
        pinentry: ($env.FILE_PWD | path join ../../modules/home/programs/dev/yubikey-pin/pinentry.py | path expand),
        fake: ($env.FILE_PWD | path join fixtures fake-pinentry | path expand),
        golden: ($env.FILE_PWD | path join golden.json),
        serial: "12345678",
        impl: $impl,
        bin: (if $bin == "" { $env.FILE_PWD | path join ../../pkgs/by-name/yubikey-pin-relay/target/debug/yubikey-pin-relay | path expand } else { $bin }),
    }
    let golden = if $record { [] } else { open $ctx.golden }
    let work = (^mktemp -d | str trim)
    let selected = (cases | where {|c| $only == "" or $c.name == $only})
    let results = ($selected | each {|c| run-case $ctx $work $golden (not $record) $c})
    let failed = ($results | where {|r| $r.problems | is-not-empty})
    for r in $results {
        if ($r.problems | is-empty) {
            print $"ok    ($r.name)"
        } else {
            print $"FAIL  ($r.name): ($r.problems | str join '; ')"
        }
    }
    print $"($results | length) cases, ($failed | length) failed"
    ^rm -rf $work
    if $record and ($failed | is-empty) {
        $results | each {|r| {name: $r.name, outs: $r.outs}} | to json --indent 2 | save --force $ctx.golden
        print "golden.json written"
    }
    if ($failed | is-not-empty) {
        exit 1
    }
}

# Rust runs one service per case, so its state carries across the steps the way a login session does.
def start-service [ctx: record, p: record] {
    if ($p.rt | str starts-with "/run/user") {
        error make {msg: "refusing to run the service against a real runtime dir"}
    }
    ^mkdir -p $p.ypdir
    ^chmod 700 $p.ypdir
    let bin = $ctx.bin
    let sock = ($p.ypdir | path join relay.sock)
    let serial = $ctx.serial
    let pin = $p.pin
    let usb = $p.usb
    let rt = $p.rt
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

def stop-service [ctx: record, p: record, id: any] {
    try { job kill $id }
    ^pkill -f $p.pin | complete | ignore
    ^pkill -f ($p.ypdir | path join relay.sock) | complete | ignore
    ^rm -f ($p.ypdir | path join relay.sock)
    sleep 100ms
}

def invocation [ctx: record, p: record] {
    if $ctx.impl == "rust" {
        [$ctx.bin "pinentry" "--fallback" $ctx.fake]
    } else {
        ["python3" $ctx.pinentry "--fallback" $ctx.fake "--card-serial" $ctx.serial "--pin-file" $p.pin "--runtime-dir" $p.rt "--usb-root" $p.usb]
    }
}

def run-case [ctx: record, work: string, golden: list, check: bool, case: record] {
    let p = (paths ($work | path join $case.name))
    make-fixtures $p
    apply-ops $p $case.setup
    let service = if $ctx.impl == "rust" { start-service $ctx $p } else { null }
    let outs = ($case.steps | enumerate | each {|s| run-step $ctx $p $s.index $s.item})
    if $ctx.impl == "rust" { stop-service $ctx $p $service }
    let ref = ($golden | where {|g| $g.name == $case.name} | get -o 0)
    let missing = if $check and $ref == null { ["no golden output for this case"] } else { [] }
    let diffs = ($outs | enumerate | each {|s|
        let own = ($s.item.problems | each {|m| $"step ($s.index): ($m)"})
        let golden_diffs = if $ref == null { [] } else { compare-golden $s.item.out ($ref.outs | get $s.index) | each {|m| $"step ($s.index): ($m)"} }
        $own ++ $golden_diffs
    } | flatten)
    {name: $case.name, problems: ($diffs ++ $missing), outs: ($outs | get out)}
}

def compare-golden [out: record, ref: record] {
    let mine = ($out | upsert tree (norm-tree $out.tree))
    let theirs = ($ref | upsert tree (norm-tree $ref.tree))
    ["exit", "stdout", "stderr", "log", "attempt", "tree"]
    | where {|k| ($mine | get $k) != ($theirs | get $k)}
    | each {|k| $"($k) differs from golden"}
}

# The service's own files and the Python-only directory line are not part of the comparison.
def norm-tree [tree: string] {
    $tree
    | lines
    | where {|l| not (($l == "yubikey-pin 700 d") or ($l | str starts-with "yubikey-pin/relay.sock") or ($l | str starts-with "yubikey-pin/state"))}
    | str join (char nl)
}

def run-step [ctx: record, p: record, idx: int, step: record] {
    apply-ops $p $step.ops
    let log = ($p.base | path join $"fake-($idx).log")
    "" | save --force --raw $log
    let run = if $step.early {
        run-early $ctx $p $log $step.input
    } else {
        run-direct $ctx $p $log $step.input
    }
    let log_text = (open --raw $log | into string)
    let ppid = ($log_text | lines | where {|l| $l starts-with "PPID "} | get -o 0 | default "PPID " | str replace "PPID " "")
    let getinfo = (($step.input | str contains "GETINFO pid") and ($step.expect.exit == 0))
    let needle = ("D " + $ppid + (char nl) + "OK" + (char nl))
    let replacement = ("D <PID>" + (char nl) + "OK" + (char nl))
    let pid_ok = ((not $getinfo) or ($run.stdout | str contains $needle))
    let stdout = if $getinfo { $run.stdout | str replace $needle $replacement } else { $run.stdout }
    let getpins = ($log_text | lines | where {|l| $l == "GETPIN"} | length)
    let problems = ([
        (if $run.exit != $step.expect.exit { "exit code differs from expectation" } else { null }),
        (if $getpins != $step.expect.getpins { "GETPIN forwarded count differs from expectation" } else { null }),
        (if not $pid_ok { "GETINFO pid is not the backend's parent pid" } else { null }),
    ] | compact)
    let snap = (snapshot $p)
    {
        out: {
            exit: $run.exit,
            stdout: $stdout,
            stderr: $run.stderr,
            log: ($log_text | str replace -r 'PPID [0-9]+' 'PPID <PID>'),
            attempt: $snap.attempt,
            tree: $snap.tree,
        },
        problems: $problems,
    }
}

def run-direct [ctx: record, p: record, log: string, text: string] {
    let argv = (invocation $ctx $p)
    let exe = ($argv | first)
    let args = ($argv | skip 1)
    let res = (with-env {FAKE_PINENTRY_LOG: $log, XDG_RUNTIME_DIR: $p.rt} {
        $text | ^$exe ...$args | complete
    })
    {stdout: ($res.stdout | into string), stderr: ($res.stderr | into string), exit: $res.exit_code}
}

# The backend answers only after the client closed its read end, so the first write fails with EPIPE.
def run-early [ctx: record, p: record, log: string, text: string] {
    let rc = ($p.base | path join python-rc)
    ^rm -f $rc
    let script = '{ sleep 1; "$@"; echo $? > "$RC_FILE"; } | true'
    let argv = (invocation $ctx $p)
    let res = (with-env {FAKE_PINENTRY_LOG: $log, RC_FILE: $rc, XDG_RUNTIME_DIR: $p.rt} {
        $text | ^/bin/sh -c $script sh ...$argv | complete
    })
    {
        stdout: ($res.stdout | into string),
        stderr: ($res.stderr | into string),
        exit: (open --raw $rc | str trim | into int),
    }
}

def snapshot [p: record] {
    let attempt = if ($p.attempt | path exists) {
        open --raw $p.attempt | into string | str replace -r '"secret_version": \[[^\]]*\]' '"secret_version": [<version>]'
    } else {
        "absent"
    }
    let tree = (^find $p.rt -mindepth 1 -printf '%P %m %y\n' | lines | sort | str join (char nl))
    {attempt: $attempt, tree: $tree}
}

def paths [base: string] {
    let rt = ($base | path join runtime)
    let ypdir = ($rt | path join yubikey-pin)
    {
        base: $base,
        rt: $rt,
        ypdir: $ypdir,
        attempt: ($ypdir | path join attempt.json),
        usb: ($base | path join usb),
        pin: ($base | path join secret openpgp-user-pin),
        real: ($base | path join secret real-pin),
        target: ($base | path join attempt-target),
    }
}

def make-fixtures [p: record] {
    ^mkdir -p $p.rt ($p.pin | path dirname) $p.usb
    ^chmod 700 $p.rt
    "123456" | save --force --raw $p.pin
    ^chmod 400 $p.pin
    "123456" | save --force --raw $p.real
    ^chmod 400 $p.real
    usb-device $p "1-2" "2" ""
}

def usb-device [p: record, name: string, devnum: string, serial: string] {
    let dir = ($p.usb | path join $name)
    ^mkdir -p $dir
    ("1050" + (char nl)) | save --force --raw ($dir | path join idVendor)
    ("1" + (char nl)) | save --force --raw ($dir | path join busnum)
    ($devnum + (char nl)) | save --force --raw ($dir | path join devnum)
    if $serial != "" {
        ($serial + (char nl)) | save --force --raw ($dir | path join serial)
    }
}

def apply-ops [p: record, ops: list] {
    for op in $ops {
        apply-op $p $op
    }
}

def apply-op [p: record, op: record] {
    match $op.op {
        "pin" => {
            ^rm -f $p.pin
            $op.value | save --force --raw $p.pin
            ^chmod 400 $p.pin
        }
        "pin-link" => {
            ^rm -f $p.pin
            ^ln -s $p.real $p.pin
        }
        "pin-remove" => { ^rm -f $p.pin }
        "pin-mode" => { ^chmod $op.value $p.pin }
        "runtime-mode" => { ^chmod $op.value $p.rt }
        "usb-add" => { usb-device $p $op.name $op.devnum $op.serial }
        "usb-devnum" => { ($op.value + (char nl)) | save --force --raw ($p.usb | path join $op.name devnum) }
        "usb-serial" => { ($op.value + (char nl)) | save --force --raw ($p.usb | path join $op.name serial) }
        "attempt" => {
            ^mkdir -p $p.ypdir
            ^chmod 700 $p.ypdir
            ^rm -f $p.attempt
            $op.value | save --raw $p.attempt
            ^chmod $op.mode $p.attempt
        }
        "attempt-link" => {
            ^mkdir -p $p.ypdir
            ^chmod 700 $p.ypdir
            "{}" | save --force --raw $p.target
            ^rm -f $p.attempt
            ^ln -s $p.target $p.attempt
        }
        _ => { error make {msg: $"unknown fixture op: ($op.op)"} }
    }
}

def st [text: string, code: int, pins: int, ops: list = []] {
    {input: $text, early: false, ops: $ops, expect: {exit: $code, getpins: $pins}}
}

def est [text: string] {
    {input: $text, early: true, ops: [], expect: {exit: 1, getpins: 0}}
}

def mkcase [name: string, steps: list] {
    {name: $name, setup: [], steps: $steps}
}

def assuan [lines: list<string>] {
    ($lines | str join (char nl)) + (char nl)
}

def session [lines: list<string>] {
    assuan ($lines | append "BYE")
}

def card-desc [counter: string, number: string] {
    let base = $"Please unlock the card%0A%0ANumber: ($number)%0AHolder: Glom"
    if $counter == "" { $base } else { $"($base)%0ACounter: ($counter)" }
}

def getpin-lines [desc: string, prompt: string, keyinfo: string] {
    [$"SETDESC ($desc)", $"SETPROMPT ($prompt)", $"SETKEYINFO ($keyinfo)", "GETPIN"]
}

def card-lines [counter: string, number: string = "1234 5678"] {
    getpin-lines (card-desc $counter $number) "PIN" "--clear"
}

def sv [counter: string] {
    session (card-lines $counter)
}

def repeat-char [c: string, n: int] {
    1..$n | each {|_| $c} | str join
}

def cases [] {
    let manual = ([
        {name: "manual-seterror", line: "SETERROR bad"},
        {name: "manual-setrepeat", line: "SETREPEAT"},
        {name: "manual-setqualitybar", line: "SETQUALITYBAR"},
        {name: "manual-setgenpin", line: "SETGENPIN"},
        {name: "manual-option", line: "OPTION pinentry-user-data=x"},
    ] | each {|m| mkcase $m.name [(st (session ([$m.line] ++ (card-lines "5"))) 0 1)]})
    [
        (mkcase "save-normal" [(st (sv "5") 0 0)])
        (mkcase "replay-refused" [(st (sv "5") 0 0) (st (sv "5") 0 1)])
        (mkcase "counter-increase-allowed" [(st (sv "5") 0 0) (st (sv "6") 0 0)])
        (mkcase "counter-missing-refused" [(st (sv "5") 0 0) (st (sv "") 0 1)])
        (mkcase "first-write-without-counter" [(st (sv "") 0 0) (st (sv "") 0 1)])
        (mkcase "device-renumbered-allowed" [(st (sv "5") 0 0) (st (sv "5") 0 0 [{op: "usb-devnum", name: "1-2", value: "3"}])])
        (mkcase "secret-replaced-allowed" [(st (sv "5") 0 0) (st (sv "5") 0 0 [{op: "pin", value: "654321"}])])
        (mkcase "serial-mismatch-qt" [(st (session (card-lines "5" "9999 9999")) 0 1)])
        (mkcase "multiple-usb-qt" [(st (sv "5") 0 1 [{op: "usb-add", name: "1-3", devnum: "3", serial: ""}])])
        (mkcase "usb-serial-mismatch-qt" [(st (sv "5") 0 1 [{op: "usb-serial", name: "1-2", value: "99999999"}])])
        (mkcase "pin-symlink-qt" [(st (sv "5") 0 1 [{op: "pin-link"}])])
        (mkcase "attempt-symlink-qt" [(st (sv "5") 0 1 [{op: "attempt-link"}])])
        (mkcase "pin-mode-644-qt" [(st (sv "5") 0 1 [{op: "pin-mode", value: "644"}])])
        (mkcase "attempt-mode-644-qt" [(st (sv "5") 0 1 [{op: "attempt", value: "{}", mode: "644"}])])
        (mkcase "runtime-mode-755-qt" [(st (sv "5") 0 1 [{op: "runtime-mode", value: "755"}])])
        (mkcase "pin-space-percent-saved" [(st (sv "5") 0 0 [{op: "pin", value: "12 3%4"}])])
        (mkcase "pin-newline-qt" [(st (sv "5") 0 1 [{op: "pin", value: ("123456" + (char nl))}])])
        (mkcase "pin-cr-qt" [(st (sv "5") 0 1 [{op: "pin", value: ("123456" + (char cr))}])])
        (mkcase "pin-short-qt" [(st (sv "5") 0 1 [{op: "pin", value: "12345"}])])
        (mkcase "pin-long-qt" [(st (sv "5") 0 1 [{op: "pin", value: (repeat-char "1" 128)}])])
        (mkcase "pin-invalid-utf8-qt" [(st (sv "5") 0 1 [{op: "pin", value: 0x[31 32 33 34 35 ff]}])])
        (mkcase "pin-utf8-saved" [(st (sv "5") 0 0 [{op: "pin", value: "密码123"}])])
        (mkcase "pin-missing-qt" [(st (sv "5") 0 1 [{op: "pin-remove"}])])
        (mkcase "prompt-admin-qt" [(st (session (getpin-lines (card-desc "5" "1234 5678") "Admin PIN" "--clear")) 0 1)])
        (mkcase "keyinfo-other-qt" [(st (session (getpin-lines (card-desc "5" "1234 5678") "PIN" "n/12345678")) 0 1)])
        (mkcase "description-not-card-qt" [(st (session (getpin-lines "Enter%20passphrase" "PIN" "--clear")) 0 1)])
        (mkcase "allow-external-cache-saved" [(st (session (["OPTION allow-external-password-cache"] ++ (card-lines "5"))) 0 0)])
        (mkcase "getinfo-pid-saved" [(st (session (["GETINFO pid"] ++ (card-lines "5"))) 0 0)])
        (mkcase "reset-clears-manual-saved" [(st (session (["SETERROR bad", "RESET"] ++ (card-lines "5"))) 0 0)])
        (mkcase "second-getpin-qt" [(st (session ((card-lines "5") ++ ["GETPIN"])) 0 1)])
        (mkcase "failed-then-saved" [(st (session ((getpin-lines "Enter%20passphrase" "PIN" "--clear") ++ (card-lines "5"))) 0 1)])
        (mkcase "inquire-relay" [(st (session ["TESTINQ", "D data", "END"]) 0 0)])
        (mkcase "line-4096-accepted" [(st (session [("OPTION ttytype=" + (repeat-char "a" 4080))]) 0 0)])
        (mkcase "line-4097-refused" [(st (session [("OPTION ttytype=" + (repeat-char "a" 4081))]) 1 0)])
        (mkcase "eof-mid-line-refused" [(st "GETINFO pid" 1 0)])
        (mkcase "eof-without-bye" [(st ("GETINFO pid" + (char nl)) 0 0)])
        (mkcase "unknown-command-forwarded" [(st (session ["FOO bar"]) 0 0)])
        (mkcase "bye-only" [(st (session []) 0 0)])
        (mkcase "early-close-epipe" [(est (session ["GETINFO pid"]))])
    ] ++ $manual
}
