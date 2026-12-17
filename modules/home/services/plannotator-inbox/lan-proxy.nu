# Forwards the listening socket that systemd passes in (LISTEN_FDS) to the Inbox's
# loopback port. The Inbox picks its port when it starts, so the port is read on each
# start of this proxy, and the proxy exits after a few idle minutes so that the next
# connection reads it again.
def main [] {
    mut port = 0
    for _ in 1..20 {
        let status = (^plannotator inbox status --json | complete)
        if $status.exit_code == 0 {
            let inbox = ($status.stdout | from json)
            if $inbox.running and ($inbox.port | describe) == "int" {
                $port = $inbox.port
                break
            }
        }
        sleep 500ms
    }
    if $port == 0 {
        error make {msg: "plannotator-inbox-lan: the Inbox is not running"}
    }
    exec @proxyd@ --exit-idle-time=5min $"127.0.0.1:($port)"
}
