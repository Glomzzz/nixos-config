# Stand in for the four commands used by the activation helpers. Only a successful manager
# restart makes the CLI report the new manager-owned PID.
def --wrapped main [...args] {
    let case = $env.SCENARIO
    let restarted = ((open -r $env.TRACE) | str contains 'restart')
    let pid = if $restarted { 333 } else if $case in [healthy managed-old missing-active] { 111 } else if $case == 'two-servers' { 222 } else { 0 }
    match ($args | str join ' ') {
        '-u' => { print '501' }
        'inbox status --json' => {
            if $case == 'stopped' { exit 1 }
            if $case == 'unresponsive' { exit 2 }
            if $case == 'invalid' { print '{}'; return }
            let version = if $restarted or $case in [healthy same-version] { 'new' } else { 'old' }
            let server = if $restarted { 333 } else { 111 }
            {running: true, pid: $server, version: $version, cli_version: 'new'} | to json -r
        }
        'inbox stop' => {
            'stop ' | save -a $env.TRACE
            if $case == 'failed-stop' { exit 1 }
        }
        'list' => {
            print "PID\tStatus\tLabel\n888\t0\torg.nixos.plannotator-inbox-lan"
            if $case == 'missing' { return }
            let value = if $pid == 0 { '-' } else { $pid }
            print $"($value)\t0\torg.nixos.plannotator-inbox"
        }
        '--user show plannotator-inbox.service --property=LoadState,CanStart,MainPID' => {
            let state = if $case in [missing missing-active] { 'not-found' } else { 'loaded' }
            let can_start = if $state == 'loaded' and $case != 'blocked' { 'yes' } else { 'no' }
            print $"MainPID=($pid)\nLoadState=($state)\nCanStart=($can_start)"
        }
        'kickstart -k gui/501/org.nixos.plannotator-inbox' | '--user restart plannotator-inbox.service' => {
            'restart ' | save -a $env.TRACE
            if $case == 'failed-restart' { exit 1 }
        }
        _ => { error make {msg: $"Unexpected arguments: ($args)"} }
    }
}
