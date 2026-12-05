# sync-home-firewall: reconciles the approved home-LAN firewall interfaces. flock serialises the dispatcher, the
# timer and the reload runs, so they never overlap; other firewall tables are not touched. Extra arguments
# (such as --exclude-interface) are passed to the reconcile script. @reconcile@, @nmcli@, @nft@ and
# @profiles@ (quoted UUIDs) are filled in by Nix.

def --wrapped main [...args: string] {
    let profiles = ([@profiles@] | each {|uuid| ["--profile" $uuid] } | flatten)
    ^flock /run/lock/nixos-home-firewall.lock "@reconcile@" --nmcli "@nmcli@" --nft "@nft@" ...$profiles ...$args
}
