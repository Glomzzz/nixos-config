# Applies services.tailnet-serve to the local tailscaled: the node-level `tailscale serve` configuration.
# It manages only the entries named in the manifest (and, to turn off one that was dropped, the ones it
# recorded last time in the state file); entries someone set by hand are not touched, unless the manifest
# asks for a full rebuild. Run as root, at boot and whenever the manifest changes.

# The CLI's own words may carry nothing secret (the targets are local), so failures are printed as they are.
# The arguments come as a list: a rest parameter would take a flag such as --yes for its own.
def run-ts [tailscale: string, args: list<string>] {
    ^$tailscale ...$args | complete
}

def wait-running [tailscale: string, seconds: int] {
    mut left = $seconds
    loop {
        let status = (run-ts $tailscale ["status" "--json"])
        if $status.exit_code == 0 {
            let backend = ($status.stdout | from json | get -o BackendState)
            if $backend == "Running" { return }
        }
        if $left <= 0 {
            error make {msg: $"tailnet-serve: tailscaled is not running a logged-in node after ($seconds) seconds"}
        }
        sleep 2sec
        $left = $left - 2
    }
}

def entry-key [entry: record] {
    $"($entry.kind):($entry.port)"
}

# Whether the serve status already has a handler of this kind on this port.
def present [status: record, entry: record] {
    let handler = ($status | get -o TCP | default {} | get -o ($entry.port | into string))
    if $handler == null { return false }
    match $entry.kind {
        "https" => (($handler | get -o HTTPS | default false) == true)
        "http" => (($handler | get -o HTTP | default false) == true)
        "tcp" => ((($handler | get -o TCPForward | default "") != "") and (($handler | get -o TerminateTLS | default "") == ""))
        "tls-terminated-tcp" => (($handler | get -o TerminateTLS | default "") != "")
        _ => false
    }
}

def read-status [tailscale: string] {
    let result = (run-ts $tailscale ["serve" "status" "--json"])
    if $result.exit_code != 0 {
        error make {msg: $"tailnet-serve: tailscale serve status failed: ($result.stderr | str trim)"}
    }
    $result.stdout | from json
}

def read-state [state: string] {
    if ($state | path exists) { open --raw $state | from json } else { [] }
}

def write-state [state: string, entries: list] {
    let dir = ($state | path dirname)
    ^install -d -m 0700 $dir
    let tmp = ($dir | path join ".managed.json.tmp")
    $entries | to json | save -f --raw $tmp
    ^chmod 0600 $tmp
    ^mv -f $tmp $state
}

def main [
    --tailscale: string = "tailscale" # the tailscale CLI
    --manifest: path # JSON: {rebuildAll, entries: [{name, kind, port, target}]}
    --state: path # where the managed kinds and ports are remembered
    --operator: string = "" # set tailscale's operator to this user when it differs
    --wait: int = 120 # seconds to wait for tailscaled to be up
] {
    let wanted = (open --raw $manifest | from json)
    wait-running $tailscale $wait

    mut failures = []

    if $operator != "" {
        let prefs = (run-ts $tailscale ["debug" "prefs"])
        let current = (if $prefs.exit_code == 0 { $prefs.stdout | from json | get -o OperatorUser } else { null })
        if $current != $operator {
            let set = (run-ts $tailscale ["set" $"--operator=($operator)"])
            if $set.exit_code != 0 { $failures = ($failures | append $"operator: ($set.stderr | str trim)") }
        }
    }

    mut previous = (read-state $state)
    if $wanted.rebuildAll {
        let reset = (run-ts $tailscale ["serve" "reset"])
        if $reset.exit_code != 0 {
            $failures = ($failures | append $"reset: ($reset.stderr | str trim)")
        } else {
            $previous = []
        }
    }

    let status = (read-status $tailscale)
    let declared = ($wanted.entries | each {|entry| entry-key $entry })
    mut kept = []

    # Turn off what an earlier apply set and the declaration dropped. A handler that is already gone
    # needs nothing, so a hand-removed entry is not retried forever.
    for old in ($previous | where {|entry| not ((entry-key $entry) in $declared) }) {
        if (present $status $old) {
            let off = (run-ts $tailscale ["serve" "--yes" $"--($old.kind)=($old.port)" "off"])
            if $off.exit_code != 0 {
                $failures = ($failures | append $"off ($old.kind):($old.port): ($off.stderr | str trim)")
                $kept = ($kept | append {kind: $old.kind, port: $old.port})
            } else {
                print $"tailnet-serve: turned off ($old.kind):($old.port)"
            }
        }
    }

    let known = ($previous | each {|entry| entry-key $entry })
    for entry in $wanted.entries {
        let key = (entry-key $entry)
        if (present $status $entry) and not ($key in $known) {
            print -e $"tailnet-serve: ($key) was set by hand; the declaration '($entry.name)' replaces it"
        }
        let applied = (run-ts $tailscale ["serve" "--bg" "--yes" $"--($entry.kind)=($entry.port)" $entry.target])
        if $applied.exit_code != 0 {
            $failures = ($failures | append $"($entry.name) ($key): ($applied.stderr | str trim)")
            # An entry an earlier apply set is still ours, so a failed update must not forget it.
            if $key in $known { $kept = ($kept | append {kind: $entry.kind, port: $entry.port}) }
        } else {
            $kept = ($kept | append {kind: $entry.kind, port: $entry.port})
            print $"tailnet-serve: ($entry.name) serves ($key) -> ($entry.target)"
        }
    }

    write-state $state $kept

    if ($failures | is-not-empty) {
        for failure in $failures { print -e $"tailnet-serve: ($failure)" }
        exit 1
    }
}
