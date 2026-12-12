# Connects one forwarded connection to the Inbox's loopback port.
#
# plannotator-inbox-lan (socat) runs this once per accepted connection with the socket on
# stdin and stdout. The Inbox picks a new port at every start, so the port is read here each
# time instead of once at start: a restarted Inbox is picked up by the next connection, the way
# systemd's socket unit re-reads it on Linux.
def main [] {
    let status = (^plannotator inbox status --json | complete)
    let inbox = (try { $status.stdout | from json } catch { null })
    let running = ($inbox != null) and ($inbox.running? | default false)
    if $running and (($inbox.port? | describe) == "int") {
        exec socat - $"TCP:127.0.0.1:($inbox.port)"
    }
    error make {msg: "plannotator-inbox-connect: the Inbox is not running"}
}
