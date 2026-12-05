# home-firewall-dispatcher INTERFACE ACTION: NetworkManager dispatcher. A link going down releases its interface;
# a link coming up reconciles the home-LAN set. @sync@ is filled in by Nix.

def --wrapped main [...args: string] {
    let iface = ($args | get -o 0 | default "")
    let action = ($args | get -o 1 | default "")
    match $action {
        "pre-down" | "down" => { ^"@sync@" --exclude-interface $iface }
        "up" | "dhcp4-change" | "dhcp6-change" | "reapply" | "connectivity-change" => { ^"@sync@" }
        _ => {}
    }
}
