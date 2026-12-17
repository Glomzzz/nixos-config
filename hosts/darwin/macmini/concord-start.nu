# Executed as root by launchd. Secret values stay in files, never in argv or the Nix store.
const state_dir = "@stateDir@"
const run_dir = "@runDir@"
const config_file = "@runDir@/profile.json"
const candidate = "@runDir@/.candidate.json"
const diagnostic_log = "@stateDir@/startup.log"
const diagnostic_tmp = "@stateDir@/.startup.log.tmp"
let seeds = ('@seeds@' | from json)
let credentials = ('@credentials@' | from json)

# Both parents are system-owned on macOS. Refuse symlinks in place of our directories.
def private-dir [path: string] {
    if (^test -L $path | complete).exit_code == 0 {
        error make {msg: "concord: refusing a symlink in place of a private directory"}
    }
    ^install -d -m 0700 $path
}

# Each line has a UTC timestamp and a fixed event name. Keep at most 32 lines
# (under 2 KiB) across attempts; never record raw renderer or concord output.
# Read at most 2 KiB even if an existing log has unexpected contents.
def status [event: string] {
    let history = (if ($diagnostic_log | path exists) {
        ^tail -c 2048 $diagnostic_log | lines | where {|line| $line =~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z [a-z-]{1,32}$' } | last 31
    } else { [] })
    let stamp = (date now | date to-timezone '+0000' | format date '%Y-%m-%dT%H:%M:%SZ')
    ^rm -f $diagnostic_tmp
    ^install -m 0600 /dev/null $diagnostic_tmp
    (($history | append $"($stamp) ($event)" | str join (char nl)) + (char nl)) | save -f --raw $diagnostic_tmp
    ^mv -f $diagnostic_tmp $diagnostic_log
}

def stop [event: string] {
    status $event
    exit 1
}

private-dir $state_dir
private-dir $run_dir
^rm -f $candidate

# At boot launchd may get here before sops. Exit and let launchd retry.
for path in ($credentials | enumerate | where {|entry| $entry.index mod 2 == 1 } | get item) {
    if not ($path | path exists) { stop 'waiting-for-sops' }
}

# Concord reads rule lists from its home directory, which here is the run directory.
try {
    private-dir ($run_dir | path join ruleset)
    for seed in ($seeds | transpose name source) {
        let dest = ($run_dir | path join ruleset $"($seed.name).list")
        if not ($dest | path exists) { ^install -m 0600 $seed.source $dest }
    }
    # Keep the last validated config for subscription fallback. A failed render
    # or check never replaces it. /var/run is not a RAM disk on macOS.
    if ($config_file | path exists) { ^install -m 0600 $config_file $candidate }
} catch { stop 'state-setup-failed' }

try {
    let rendered = (^@renderer@ --core concord --dashboard-port @dashboardPort@ --base @base@ ...$credentials --clash-secret-file "@stateDir@/clash-secret" --cache-file "@stateDir@/nodes.gpg" --unlocked-file "@runDir@/unlocked-nodes.json" --gpg @gpg@ --gpg-home "@runDir@/gnupg" --gpg-keyring @yubikeyPub@ --gpg-recipient 33563CF7FB3FA0495B923B61267A09581BF0FA83 --output $candidate | complete)
    if $rendered.exit_code != 0 {
        ^rm -f $candidate
        stop 'render-failed'
    }
} catch {
    ^rm -f $candidate
    stop 'render-failed'
}

# concord-check refuses anything above info level, not only a profile that fails to load.
try {
    let checked = (^@check@ $candidate --concord @concord@ | complete)
    if $checked.exit_code != 0 {
        ^rm -f $candidate
        stop 'config-check-failed'
    }
} catch {
    ^rm -f $candidate
    stop 'config-check-failed'
}

try { ^mv -f $candidate $config_file } catch {
    ^rm -f $candidate
    stop 'config-install-failed'
}
status 'launching-concord'
# Replace this process so launchd directly supervises concord and sees its exit status.
exec @concord@ run -c $config_file -d $run_dir
