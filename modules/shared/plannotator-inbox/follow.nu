# A new Inbox exits successfully when another process already serves this user's data directory.
# Compare the actual server with the service manager, even when the unit itself is idle.
def inbox-status [] {
    let status = (^plannotator inbox status --json | complete)
    if $status.exit_code == 1 { return null }
    if $status.exit_code != 0 { error make {msg: 'Could not read Plannotator Inbox status'} }
    let inbox = ($status.stdout | from json)
    if (not $inbox.running or ($inbox.pid | describe) != 'int' or $inbox.pid <= 0
        or ($inbox.version | is-empty) or ($inbox.cli_version | is-empty)) {
        error make {msg: 'Invalid Plannotator Inbox status'}
    }
    $inbox
}

# The manager must confirm that it can start the job before we relinquish a detached Inbox.
# Its PID lookup returns 0 for an idle job and fails for a missing one.
export def follow-inbox [manager: string, get_pid: closure, restart: closure] {
    let inbox = (inbox-status)
    if $inbox == null { return } # Respect a clean stop.
    let pid = (do $get_pid)
    if $pid == $inbox.pid and $inbox.version == $inbox.cli_version { return }

    print $"Returning Plannotator Inbox to ($manager): PID ($inbox.pid), ($inbox.version) -> ($inbox.cli_version)"
    if $pid != $inbox.pid {
        # Only the CLI knows how to identify and stop a detached server safely. Its restart
        # command would start another detached process, so leave startup to the manager.
        ^plannotator inbox stop
    }
    do $restart

    # A successful restart can precede the socket binding, or mean the new process exited
    # because another client won the race. Check the PID and version clients actually reach.
    for _ in 1..20 {
        sleep 250ms
        let current = (inbox-status)
        if $current != null and $current.pid == (do $get_pid) and $current.version == $current.cli_version {
            return
        }
    }
    error make {msg: $"The installed Plannotator Inbox did not come up under ($manager)"}
}
