use @follow@ follow-inbox

def main [] {
    if ($env.XDG_RUNTIME_DIR? | is-empty) {
        $env.XDG_RUNTIME_DIR = $"/run/user/(^id -u | str trim)"
    }
    let unit = 'plannotator-inbox.service'
    follow-inbox systemd {||
        # The Inbox supplies the base unit. A drop-in alone is not a usable replacement.
        let job = (^systemctl --user show $unit --property=LoadState,CanStart,MainPID
            | lines | parse '{key}={value}' | transpose -r -d)
        if $job.LoadState != 'loaded' or $job.CanStart != 'yes' {
            error make {msg: $"Cannot start ($unit); leaving the Inbox alone"}
        }
        $job.MainPID | into int
    } {|| ^systemctl --user restart $unit }
}
