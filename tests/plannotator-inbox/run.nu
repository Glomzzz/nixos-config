# Run with nu --no-config-file tests/plannotator-inbox/run.nu on either macOS or Linux.
# Both adapters run with a private PATH: no command can reach a real Inbox or service manager.
def main [] {
    let root = ($env.FILE_PWD | path join ../.. | path expand)
    let tmp = (mktemp -d)
    let stub = ($"#!($nu.current-exe) --no-config-file\n" + (open -r ($env.FILE_PWD | path join fixture.nu)))
    for name in [plannotator systemctl launchctl id] {
        let path = ($tmp | path join $name)
        $stub | save $path
        ^chmod +x $path
    }
    let adapters = [
        'hosts/darwin/macmini/plannotator-inbox-follow.nu'
        'modules/home/services/plannotator-inbox/follow-package.nu'
    ]
    let follow = ($root | path join modules/shared/plannotator-inbox/follow.nu)
    let helper = ($tmp | path join check.nu)
    let trace = ($tmp | path join trace)
    let cases = [
        [scenario, actions, success];
        [healthy '' true]
        [stopped '' true]
        [missing '' false]
        [unresponsive '' false]
        [invalid '' false]
        [failed-stop 'stop ' false]
        [managed-old 'restart ' true]
        [idle 'stop restart ' true]
        [same-version 'stop restart ' true]
        [two-servers 'stop restart ' true]
        [failed-restart 'stop restart ' false]
    ]
    for adapter in $adapters {
        open -r ($root | path join $adapter) | str replace '@follow@' ($follow | to nuon) | save -f $helper
        # An active PID does not imply a restartable unit. Also refuse a detached takeover
        # if the unit is loaded but cannot be started.
        let checks = if ($adapter | str ends-with 'follow-package.nu') {
            $cases | append [
                {scenario: missing-active, actions: '', success: false}
                {scenario: blocked, actions: '', success: false}
            ]
        } else { $cases }
        for case in $checks {
            '' | save -f $trace
            let result = (with-env {PATH: [$tmp], SCENARIO: $case.scenario, TRACE: $trace} {
                ^$nu.current-exe --no-config-file $helper | complete
            })
            let actions = (open -r $trace)
            if $actions != $case.actions or ($result.exit_code == 0) != $case.success {
                error make {msg: $"($adapter) ($case.scenario): actions '($actions)', exit ($result.exit_code): ($result.stderr)"}
            }
        }
        print $"($adapter): ($checks | length) cases passed"
    }
    rm -r $tmp
}
