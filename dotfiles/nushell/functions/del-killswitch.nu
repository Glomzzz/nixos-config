# Deletes the mihomo-killswitch nftables table (modules/nixos/services/proxy-support.nix): the rules that reject host egress
# while neither proxy core is running. Use it when a core cannot start and the host has no network. Needs root, so it
# calls sudo. Only that table is removed; nixos-fw and the other tables stay. The table comes back at the next
# firewall load: nixos-rebuild switch, systemctl reload nftables, or a reboot. Start a core first when you can: with
# the table gone, nothing stops the host's traffic from leaving by the real address.
def del-killswitch [] {
    let family = "inet"
    let name = "mihomo-killswitch"
    let listed = (^sudo nft list tables | complete)
    if $listed.exit_code != 0 {
        error make {msg: $"del-killswitch: nft list tables failed: ($listed.stderr | str trim)"}
    }
    let loaded = ($listed.stdout | lines | any {|line| ($line | str trim) == $"table ($family) ($name)" })
    if not $loaded {
        print $"del-killswitch: table ($family) ($name) is not loaded, nothing to delete"
        return
    }
    let deleted = (^sudo nft delete table $family $name | complete)
    if $deleted.exit_code != 0 {
        error make {msg: $"del-killswitch: nft delete table failed: ($deleted.stderr | str trim)"}
    }
    # No parentheses in the text: inside $"..." they would run as a subexpression.
    print $"del-killswitch: deleted table ($family) ($name); it returns at the next nftables load: nixos-rebuild switch, systemctl reload nftables, or a reboot"
}
