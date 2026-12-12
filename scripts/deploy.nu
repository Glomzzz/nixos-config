#!/usr/bin/env -S nu --no-config-file
# Build ~/nc/nixos-config (host "nixos") through the local proxy, then optionally activate it.
#
# Usage:
#   scripts/deploy.nu             build only; nothing is activated (default)
#   scripts/deploy.nu --dry-run   evaluate and list what a build would fetch and build
#   scripts/deploy.nu --switch    build, then activate after confirmation
#
# Environment:
#   DEPLOY_PROXY       proxy URL tried before the built-in candidates
#   NIXOS_SECRETS_DIR  local nixos-secrets checkout (default: ~/nixos-secrets)
#   DEPLOY_MAX_JOBS    derivations built in parallel (default: 24)
#
# The flake is evaluated as root because the secrets checkout has root-only files
# (.jj metadata).
# Run as your normal user (glom); the script calls sudo where needed.

# Both candidates are mihomo listeners (modules/shared/mihomo/base.nix: socks-port 20170, mixed-port 20172).
# Earlier timings on GitHub archives ranked SOCKS5 20170 ahead of the mixed port 20172.
const PROXY_CANDIDATES = ["socks5h://127.0.0.1:20170", "http://127.0.0.1:20172"]
const NO_PROXY_LIST = "localhost,127.0.0.1,::1,10.0.0.0/8,172.16.0.0/12,192.168.0.0/16,100.64.0.0/10,mirrors.ustc.edu.cn"
const PROXY_VARS = "http_proxy,https_proxy,HTTP_PROXY,HTTPS_PROXY,all_proxy,ALL_PROXY,no_proxy,NO_PROXY,NIX_CONFIG"
const DROPIN = "/run/systemd/system/nix-daemon.service.d/proxy.conf"
const HOST = "nixos"

def say [msg: string] {
    print ("==> " + $msg)
}

def die [msg: string] {
    print -e ("error: " + $msg)
    exit 1
}

def usage-text []: nothing -> string {
    open --raw $env.CURRENT_FILE | lines | slice 1..15 | each {|l| $l | str replace -r '^# ?' '' } | str join "\n"
}

def stamp [] {
    date now | date to-timezone UTC | format date '%Y%m%dT%H%M%SZ'
}

def probe-proxy [proxy: string]: nothing -> bool {
    for url in ["https://cache.nixos.org/nix-cache-info", "https://github.com", "https://static.crates.io/crates/allocator-api2/0.2.21/download"] {
        let code = (^curl -sS -x $proxy --max-time 20 -o /dev/null -w '%{http_code}' $url | complete | get stdout | str trim)
        if $code != "200" { return false }
    }
    true
}

# The first candidate that passes every probe, twice each; "" when none does.
def choose-proxy [candidates: list<string>]: nothing -> string {
    for candidate in $candidates {
        for i in 1..2 {
            if (probe-proxy $candidate) { return $candidate }
        }
    }
    ""
}

# Environment for the build. The NIX_CONFIG line gives flaky routes more time and retries.
def proxy-env [proxy: string]: nothing -> record {
    let base = {NIX_CONFIG: "connect-timeout = 60\nstalled-download-timeout = 300\ndownload-attempts = 10"}
    if $proxy == "" {
        $base | merge {no_proxy: $NO_PROXY_LIST, NO_PROXY: $NO_PROXY_LIST}
    } else {
        $base | merge {http_proxy: $proxy, https_proxy: $proxy, HTTP_PROXY: $proxy, HTTPS_PROXY: $proxy, all_proxy: $proxy, ALL_PROXY: $proxy, no_proxy: $NO_PROXY_LIST, NO_PROXY: $NO_PROXY_LIST}
    }
}

# Routes nix-daemon through the proxy with a systemd drop-in (downloads run in the daemon, not here).
def apply-proxy [proxy: string, candidates: list<string>] {
    if $proxy == "" {
        say ("warning: no proxy candidate passed every probe (" + ($candidates | str join " ") + "); downloads go direct and may time out")
        if ($DROPIN | path exists) {
            say "removing the stale nix-daemon proxy drop-in"
            ^sudo rm -f $DROPIN
            ^sudo systemctl daemon-reload
            ^sudo systemctl restart nix-daemon
        }
        return
    }
    say ("proxy " + $proxy + " passes the probes; routing nix-daemon through it (CN mirror and LAN stay direct)")
    ^sudo install -d -m 0755 ($DROPIN | path dirname)
    let pairs = ((["http_proxy", "https_proxy", "HTTP_PROXY", "HTTPS_PROXY", "all_proxy", "ALL_PROXY"] | each {|v| [$v, $proxy] })
        ++ (["no_proxy", "NO_PROXY"] | each {|v| [$v, $NO_PROXY_LIST] }))
    let lines = (["[Service]"] ++ ($pairs | each {|p| $"Environment=\"($p.0)=($p.1)\"" }))
    $"($lines | str join "\n")\n" | ^sudo tee $DROPIN | ignore
    ^sudo systemctl daemon-reload
    ^sudo systemctl restart nix-daemon
}

# A failed build is retried only for a transfer failure in its log.
def is-network-failure [log: string]: nothing -> bool {
    (open --raw $log) =~ '(?m)^error: unable to download|Failed to download tarball|ReadTimeoutError|ConnectTimeoutError|ConnectionError|Timeout was reached|Failed sending data|SSL connect error|Could not resolve host|Connection refused'
}

def download-range [url: string, part: string, start: int, end: int]: nothing -> bool {
    for i in 1..5 {
        let code = (^curl -sSL --max-time 1200 --speed-time 60 --speed-limit 1000 -r $"($start)-($end)" -o $part -w '%{http_code}' $url | complete | get stdout | str trim)
        if $code == "206" { return true }
        sleep 3sec
    }
    false
}

# Eight parallel ranges for a large single-URL download. Returns false when any range fails.
def fetch-ranged [url: string, dest: string, size: int]: nothing -> bool {
    let streams = 8
    let chunk = ((($size + $streams - 1) / $streams) | math floor | into int)
    let ranges = (0..7 | each {|i|
        let s = ($i * $chunk)
        let e = ([($s + $chunk - 1), ($size - 1)] | math min)
        {i: $i, s: $s, e: $e}
    } | where {|r| $r.s <= $r.e })
    let results = ($ranges | par-each {|r| download-range $url $"($dest).part($r.i)" $r.s $r.e })
    let parts = ($ranges | each {|r| $"($dest).part($r.i)" })
    if not ($results | all {|ok| $ok }) {
        for p in $parts { ^rm -f $p }
        return false
    }
    ^cat ...$parts | save -f --raw $dest
    for p in $parts { ^rm -f $p }
    (^stat -c %s $dest | str trim | into int) == $size
}

# Downloads one URL to dest; large files with range support go through fetch-ranged first.
def fetch-file [url: string, dest: string] {
    let headers = (^curl -sIL --max-time 30 $url | complete | get stdout | lines | each {|l| $l | str replace -a "\r" "" | str trim })
    mut size = 0
    mut accept = ""
    for h in $headers {
        let kv = ($h | parse --regex '^(?<k>[^:\s]+):\s*(?<v>.*)$')
        if ($kv | is-not-empty) {
            let key = ($kv | first | get k | str lowercase)
            let value = ($kv | first | get v | str trim)
            if $key == "content-length" { $size = (try { $value | into int } catch { 0 }) }
            if $key == "accept-ranges" { $accept = $value }
        }
    }
    if (($size >= 8388608) and ($accept == "bytes")) {
        if (fetch-ranged $url $dest $size) { return }
        say "ranged download failed; falling back to one stream"
    }
    let r = (^curl -fsSL --retry 20 --retry-all-errors --retry-delay 3 --speed-time 60 --speed-limit 1000 -C - -o $dest $url | complete)
    if $r.exit_code != 0 { error make {msg: ("download failed: " + $url)} }
}

# Fetches one flat sha256 fixed-output download into the store, unless the path is already valid.
def prefetch-one [drv: string, state: string] {
    let shown = (^nix derivation show $drv | complete)
    if $shown.exit_code != 0 { return }
    let json = $shown.stdout
    let hash = (($json | parse --regex '"outputHash":"(?<h>[^"]+)"') | get -o 0.h | default "")
    if not ($hash | str starts-with "sha256-") { return }
    if not ($json =~ '"outputHashMode":"flat"') { return }
    let urls_raw = (($json | parse --regex '"urls":\[(?<u>[^\]]*)\]') | get -o 0.u | default "")
    let urls = ($urls_raw | split row '"' | where {|s| $s starts-with "http" })
    if ($urls | is-empty) { return }
    let out = (^nix-store -q --outputs $drv | complete | get stdout | lines | get -o 0 | default "")
    if (^nix path-info $out | complete | get exit_code) == 0 { return }
    let name = ($out | str replace -r '^/nix/store/[^-]*-' '')
    let tmp = (^mktemp -d $"($state)/prefetch.XXXXXX" | str trim)
    for url in $urls {
        say ("prefetching " + $name + " from " + $url)
        let ok = (try {
            fetch-file $url $"($tmp)/($name)"
            let added = (^nix-store --add-fixed sha256 $"($tmp)/($name)" | complete)
            ($added.exit_code == 0) and (($added.stdout | str trim) == $out)
        } catch { false })
        if $ok {
            say ("prefetched " + $name)
            ^rm -rf $tmp
            return
        }
        say ("  not usable from " + $url + "; trying the next URL")
        ^rm -f $"($tmp)/($name)"
    }
    ^rm -rf $tmp
    say ("warning: could not prefetch " + $name + "; the builder will fetch it")
}

# Derivations listed under "derivations will be built:" in a dry-build log.
def prefetch-plan [log: string]: nothing -> list<string> {
    mut found = false
    mut plan = []
    for line in (open --raw $log | lines) {
        if ($line =~ 'derivations will be built:') {
            $found = true
            continue
        }
        if $found {
            if ($line =~ '^  /nix/store/.*\.drv$') {
                $plan = ($plan | append ($line | str trim))
            } else {
                break
            }
        }
    }
    $plan
}

# Runs a command with its output streamed to the terminal and appended to log. True on success.
def run-logged [cmd: list<string>, log: string]: nothing -> bool {
    try {
        run-external ($cmd | first) ...($cmd | skip 1) o+e>| tee { save --append --raw $log }
        true
    } catch { false }
}

# Runs a command with its output written to log only. True on success.
def run-to-file [cmd: list<string>, log: string]: nothing -> bool {
    try {
        run-external ($cmd | first) ...($cmd | skip 1) o+e> $log
        true
    } catch { false }
}

def --wrapped main [...args: string] {
    mut switch = false
    mut dry_run = false
    for arg in $args {
        match $arg {
            "--switch" => { $switch = true }
            "--dry-run" => { $dry_run = true }
            "-h" | "--help" => {
                print (usage-text)
                exit 0
            }
            _ => {
                print -e ("unknown argument: " + $arg + "\n")
                print -e (usage-text)
                exit 2
            }
        }
    }
    if $switch and $dry_run { die "--switch and --dry-run cannot be combined" }
    if ((^id -u | str trim) == "0") { die "run as your normal user (glom); the script calls sudo where needed" }

    # Set before anything runs, so every command below inherits it.
    load-env {NIX_CONFIG: "connect-timeout = 60\nstalled-download-timeout = 300\ndownload-attempts = 10"}

    let dir = ($env.CURRENT_FILE | path dirname | path join ".." | path expand)
    let secrets_dir = (if (($env | get -o NIXOS_SECRETS_DIR | default "") != "") { $env.NIXOS_SECRETS_DIR } else { $"($env.HOME)/nixos-secrets" })
    let state_home = (if (($env | get -o XDG_STATE_HOME | default "") != "") { $env.XDG_STATE_HOME } else { $"($env.HOME)/.local/state" })
    let state = ($state_home | path join "nc-deploy")
    let action = (if $dry_run { "dry-build" } else { "build" })
    let candidates = (if (($env | get -o DEPLOY_PROXY | default "") != "") { [$env.DEPLOY_PROXY] ++ $PROXY_CANDIDATES } else { $PROXY_CANDIDATES })

    for f in ["flake.nix", "hosts/nixos/zephyrus/default.nix", "hardware/zephyrus/default.nix"] {
        if not (($dir | path join $f) | path exists) { die ("missing " + ($dir | path join $f)) }
    }
    if not (($secrets_dir | path join "flake.nix") | path exists) {
        die ("secrets flake not found at " + $secrets_dir + " (set NIXOS_SECRETS_DIR)")
    }
    for cmd in ["git", "curl", "nixos-rebuild", "sudo"] {
        if (which $cmd | is-empty) { die ($cmd + " is not in PATH") }
    }
    ^mkdir -p $state
    cd $state

    say ("repository: " + $dir)
    # The flake only sees git-tracked files, so untracked files would be silently missing.
    let untracked = (^git -C $dir ls-files --others --exclude-standard | complete | get stdout | str trim)
    if $untracked != "" { die ("untracked files are invisible to the flake; git add them:\n" + $untracked) }
    if (^git -C $dir status --porcelain | complete | get stdout | str trim) != "" {
        say ("warning: uncommitted changes in " + $dir + "; the flake evaluates the working tree")
    }
    let vendor = (try { open --raw /sys/class/dmi/id/sys_vendor | str trim } catch { "" })
    let product = (try { open --raw /sys/class/dmi/id/product_name | str trim } catch { "" })
    say ("machine: " + $vendor + " / " + $product)

    # Same read-only GitHub token as the Justfile: sops-nix installs it at
    # /run/secrets/nix/github-read-token, NIX_GITHUB_TOKEN_FILE overrides that, and the older
    # per-user file is still honoured.
    let token_file = (if (($env | get -o NIX_GITHUB_TOKEN_FILE | default "") != "") { $env.NIX_GITHUB_TOKEN_FILE } else if ("/run/secrets/nix/github-read-token" | path exists) { "/run/secrets/nix/github-read-token" } else { ($env | get -o XDG_CONFIG_HOME | default ($env.HOME | path join ".config")) | path join "nixos" "github-read-token" })
    let wrap = (if (($token_file | path exists) or (($env | get -o NIX_GITHUB_TOKEN_FILE | default "") != "")) { [($dir | path join "scripts" "with-github-token"), "--"] } else { [] })

    say "sudo is needed to route nix-daemon, read the secrets checkout, and build"
    ^sudo -v

    let proxy = (choose-proxy $candidates)
    apply-proxy $proxy $candidates
    if $proxy == "" { hide-env -i all_proxy ALL_PROXY }
    load-env (proxy-env $proxy)

    let rebuild = ["sudo", ("--preserve-env=" + $PROXY_VARS), "nixos-rebuild"]
    let max_jobs = ($env | get -o DEPLOY_MAX_JOBS | default "24")
    if not ($max_jobs =~ '^[1-9][0-9]*$') { die ("DEPLOY_MAX_JOBS must be a positive integer, got '" + $max_jobs + "'") }
    let rebuild_args = ["--flake", ($dir + "#" + $HOST), "--max-jobs", $max_jobs, "--no-update-lock-file", "--override-input", "nixos-secrets", ("path:" + $secrets_dir)]

    if $action == "build" {
        let plan_log = ($state | path join $"(stamp)-plan.log")
        say ("planning the build (dry-build) to prefetch fixed-output downloads; log: " + $plan_log)
        if not (run-to-file ($wrap ++ $rebuild ++ ["dry-build"] ++ $rebuild_args) $plan_log) {
            say "warning: dry-build failed; the build will report the error"
        }
        for drv in (prefetch-plan $plan_log) {
            prefetch-one $drv $state
        }
    }

    mut attempt = 1
    let max_attempts = 3
    loop {
        let log = ($state | path join $"(stamp)-($action).log")
        say ("nixos-rebuild " + $action + " " + $HOST + " (attempt " + ($attempt | into string) + "/" + ($max_attempts | into string) + "); nothing is activated. Log: " + $log)
        if (run-logged ($wrap ++ $rebuild ++ [$action] ++ $rebuild_args) $log) { break }
        if (($attempt >= $max_attempts) or (not (is-network-failure $log))) {
            die ($action + " failed (log: " + $log + ")")
        }
        $attempt = $attempt + 1
        say ("build hit transfer failures; finished outputs are kept. Re-probing proxies in 20 s, then attempt " + ($attempt | into string) + "/" + ($max_attempts | into string))
        sleep 20sec
        let retry = (choose-proxy $candidates)
        apply-proxy $retry $candidates
        if $retry == "" { hide-env -i all_proxy ALL_PROXY }
        load-env (proxy-env $retry)
    }

    if $dry_run {
        say "dry run finished; nothing was built or activated"
        exit 0
    }
    say ("build OK: " + (^readlink -f ($state | path join "result") | str trim))

    if not $switch {
        say ("not activated. Review, then run: " + $env.CURRENT_FILE + " --switch")
        exit 0
    }
    if not (is-terminal --stdin) { die "--switch needs an interactive terminal to confirm" }
    let answer = (input "Activate with nixos-rebuild switch now? [y/N] ")
    if not ($answer in ["y", "Y"]) {
        say "not activated"
        exit 0
    }
    let log = ($state | path join $"(stamp)-switch.log")
    say ("nixos-rebuild switch " + $HOST + "; log: " + $log)
    if not (run-logged ($wrap ++ $rebuild ++ ["switch"] ++ $rebuild_args) $log) {
        die ("switch failed (log: " + $log + ")")
    }
    say "activated"
}
