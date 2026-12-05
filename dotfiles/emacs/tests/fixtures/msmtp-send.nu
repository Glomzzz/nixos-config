#!/usr/bin/env -S nu --no-config-file
# Offline sendmail fixture: never opens a socket or reads credentials.

def --wrapped main [...args: string] {
    let root = ($env | get -o MAIL_ASYNC_TEST_ROOT | default "")
    if $root == "" {
        print -e "MAIL_ASYNC_TEST_ROOT must name the test directory"
        exit 1
    }
    "started\n" | save --append --raw ($root | path join "starts")
    "" | save -f --raw ($root | path join "started")
    let deadline = ((date now) + 10sec)
    while not (($root | path join "release") | path exists) {
        if (date now) > $deadline {
            print -e "synthetic transport timed out"
            exit 75
        }
        sleep 20ms
    }
    let quoted = ($args | each {|a| $a | to json } | str join ", ")
    $"[($quoted)]\n" | save -f --raw ($root | path join "arguments.json")
    let wire = ($root | path join "wire.eml")
    ^cat o> $wire
    if ($env | get -o MAIL_ASYNC_TEST_FAIL | default "") == "1" {
        print -e "synthetic SMTP rejection"
        exit 69
    }
    print "synthetic SMTP acceptance"
}
