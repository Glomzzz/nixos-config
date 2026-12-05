# mihomo-tun-dns: once mihomo starts, makes the TUN DNS preferred for every name. Failures are
# ignored so they never stop mihomo. Runs as root (ExecStartPost with "+").
# @ip@ and @resolvectl@ are filled in by Nix.

def main [] {
    # Wait up to 10 s for the TUN link to appear.
    for _ in 1..100 {
        if (^"@ip@" link show mihomo0 | complete | get exit_code) == 0 { break }
        sleep 100ms
    }
    # mihomo always uses 198.18.0.1/30 for the TUN, so the resolver sits in that subnet.
    # dns-hijack answers any port-53 query.
    ^"@resolvectl@" dns mihomo0 198.18.0.2 | complete | ignore
    ^"@resolvectl@" domain mihomo0 '~.' | complete | ignore
}
