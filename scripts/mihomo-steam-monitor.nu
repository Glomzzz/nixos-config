#!/usr/bin/env -S nu --no-config-file
# mihomo-steam-monitor: records Steam connections that mihomo sends through a proxy node.
#
# Polls the mihomo controller's /connections endpoint and appends each new (host or destination, port, process,
# node) combination to a TSV file, and prints it. A connection is recorded when its node is not DIRECT and it looks
# Steam-related by host, by process name, or by executable path. --all records every proxied connection instead.
#
# Run it while Steam is open, then stop it with Ctrl-C:
#
#   $env.MIHOMO_SECRET = (sudo cat /var/lib/mihomo/clash-secret | str trim)
#   scripts/mihomo-steam-monitor.nu --out ~/steam-proxied.tsv

const STEAM_HOST = '(?i)steam|valve|dota|csgo|underlords|artifact|s\.team|hwcdn|qtlglb|bscstorage|eccdnx|pinyuncloud|8686c|queniu|pphimalayan|clngaa|manlaxy|wmsj'
const STEAM_PATH = '(?i)steam|proton|compatdata|pressure-vessel|wine|dota|gamescope|vrserver|vrmonitor'
const COLUMNS = ["first_seen" "host" "destination" "port" "process" "node" "chain" "rule" "rule_payload"]

# The value as text, or the fallback when it is missing, empty or zero (Python's "or" on these fields).
def text-or [value: any, fallback: string]: nothing -> string {
    if ($value == null) or ($value == "") or ($value == 0) or ($value == false) {
        $fallback
    } else {
        $"($value)"
    }
}

def describe-connection [conn: record]: nothing -> record {
    let meta = ($conn | get -o metadata | default {})
    let chains = ($conn | get -o chains | default [])
    let path = (text-or ($meta | get -o processPath) (text-or ($meta | get -o process) ""))
    {
        host: (text-or ($meta | get -o host) ""),
        destination: (text-or ($meta | get -o destinationIP) ""),
        port: (text-or ($meta | get -o destinationPort) ""),
        process: (if $path == "" { "" } else { $path | path basename }),
        path: $path,
        node: (text-or ($chains | get -o 0) ""),
        chain: ($chains | str join " > "),
        rule: (text-or ($conn | get -o rule) ""),
        rule_payload: (text-or ($conn | get -o rulePayload) ""),
    }
}

def proxied [info: record]: nothing -> bool {
    ($info.node != "") and ($info.node != "DIRECT") and (not ($info.node | str starts-with "REJECT"))
}

def steam-related [info: record]: nothing -> bool {
    ($info.host =~ $STEAM_HOST) or ($info.path =~ $STEAM_PATH) or ($info.process =~ $STEAM_PATH)
}

# One poll of the controller. Status 0 means the controller was not reachable.
def fetch-connections [controller: string, secret: string]: nothing -> record {
    let auth = (if $secret == "" { [] } else { ["-H" $"Authorization: Bearer ($secret)"] })
    let r = (^curl -sSL --max-time 5 ...$auth -w "\n%{http_code}" $"http://($controller)/connections" | complete)
    let parts = ($r.stdout | str trim | split row "\n")
    {
        status: (try { $parts | last | into int } catch { 0 }),
        body: ($parts | drop 1 | str join "\n"),
        error: ($r.stderr | str trim),
    }
}

def parse-args [args: list<string>]: nothing -> record {
    mut out = "steam-proxied.tsv"
    mut controller = "127.0.0.1:9090"
    mut interval = 1.0
    mut all = false
    mut i = 0
    while $i < ($args | length) {
        let flag = ($args | get $i)
        if $flag == "--all" {
            $all = true
            $i = $i + 1
            continue
        }
        let value = ($args | get -o ($i + 1) | default "")
        match $flag {
            "--out" => { $out = $value }
            "--controller" => { $controller = $value }
            "--interval" => { $interval = ($value | into float) }
            _ => {
                print -e $"unknown argument: ($flag)"
                exit 2
            }
        }
        $i = $i + 2
    }
    {out: $out, controller: $controller, interval: $interval, all: $all}
}

def --wrapped main [...args: string] {
    let opts = (parse-args $args)
    let secret = ($env | get -o MIHOMO_SECRET | default "")
    mut seen = []

    # The header is written when the file is new or empty, as the append-mode Python did.
    if (^test -s $opts.out | complete | get exit_code) != 0 {
        (($COLUMNS | str join "\t") + "\n") | save --append --raw $opts.out
    }

    # The running count lives in the environment, because a catch block cannot capture a mutable variable.
    $env.MONITOR_UNIQUE = 0
    try {
        loop {
            let r = (fetch-connections $opts.controller $secret)
            if $r.status == 0 {
                print -e $"controller unreachable: ($r.error)"
                sleep ($opts.interval * 1sec)
                continue
            }
            if $r.status == 401 {
                print -e "controller returned HTTP 401; set MIHOMO_SECRET"
                exit 1
            }
            if $r.status >= 400 {
                print -e $"controller returned HTTP ($r.status)"
                exit 1
            }
            let connections = ($r.body | from json | get -o connections | default [])
            for conn in $connections {
                let info = (describe-connection $conn)
                if not (proxied $info) { continue }
                if (not $opts.all) and (not (steam-related $info)) { continue }
                let first = (if $info.host != "" { $info.host } else { $info.destination })
                let key = ([$first $info.port $info.process $info.node] | str join "\t")
                if $key in $seen { continue }
                $seen = ($seen ++ [$key])
                $env.MONITOR_UNIQUE = ($seen | length)
                let row = [(date now | format date "%Y-%m-%dT%H:%M:%S") $info.host $info.destination $info.port $info.process $info.node $info.chain $info.rule $info.rule_payload]
                (($row | str join "\t") + "\n") | save --append --raw $opts.out
                print ($row | first 6 | str join "  ")
            }
            sleep ($opts.interval * 1sec)
        }
    } catch {|err|
        if ($err.msg | str contains -i "interrupt") {
            print -e $"stopped; ($env | get -o MONITOR_UNIQUE | default 0) unique connections in ($opts.out)"
            exit 0
        }
        error make {msg: $err.msg}
    }
}
