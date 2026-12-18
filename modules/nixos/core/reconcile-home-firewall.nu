#!/usr/bin/env -S nu --no-config-file
# sync-home-firewall: reconciles the nftables set of home-LAN interfaces from explicitly approved NetworkManager
# profiles. Usage: sync-home-firewall --nmcli PATH --nft PATH [--profile UUID]... [--exclude-interface NAME]
# A failed NetworkManager query closes the set, so stale trust is never kept.

const INTERFACE = '^[A-Za-z0-9_.:-]{1,15}$'

def approved-interfaces [output: string, profiles: list<string>, excluded: string]: nothing -> list<string> {
    $output
    | lines
    | each {|line|
        let parts = ($line | split row ":")
        if ($parts | length) < 2 {
            null
        } else {
            let uuid = ($parts | first)
            let interface = ($parts | skip 1 | str join ":")
            if ($uuid in $profiles) and ($interface != $excluded) and ($interface =~ $INTERFACE) and (not ($interface in ["lo" "tailscale0"])) {
                $interface
            } else {
                null
            }
        }
    }
    | compact
    | uniq
    | sort
}

def transaction [interfaces: list<string>]: nothing -> string {
    let flush = "flush set inet nixos-fw home-lan-interfaces"
    if ($interfaces | is-empty) {
        $"($flush)\n"
    } else {
        let elements = ($interfaces | each {|interface| $"\"($interface)\"" } | str join ", ")
        $"($flush)\nadd element inet nixos-fw home-lan-interfaces { ($elements) }\n"
    }
}

def parse-args [args: list<string>]: nothing -> record {
    mut nmcli = ""
    mut nft = ""
    mut profiles = []
    mut exclude = ""
    mut i = 0
    while $i < ($args | length) {
        let flag = ($args | get $i)
        let value = ($args | get -o ($i + 1) | default "")
        match $flag {
            "--nmcli" => { $nmcli = $value }
            "--nft" => { $nft = $value }
            "--profile" => { $profiles = ($profiles ++ [$value]) }
            "--exclude-interface" => { $exclude = $value }
            _ => {
                print -e $"unknown argument: ($flag)"
                exit 2
            }
        }
        $i = $i + 2
    }
    if ($nmcli == "") or ($nft == "") {
        print -e "--nmcli and --nft are required"
        exit 2
    }
    {nmcli: $nmcli, nft: $nft, profiles: $profiles, exclude: $exclude}
}

def --wrapped main [...args: string] {
    let parsed = (parse-args $args)
    let nmcli = $parsed.nmcli
    let nft = $parsed.nft
    let query = (^$nmcli --terse --escape no --fields UUID,DEVICE connection show --active | complete)
    let output = (if $query.exit_code == 0 { $query.stdout } else { "" })
    let interfaces = (approved-interfaces $output $parsed.profiles $parsed.exclude)
    let applied = ((transaction $interfaces) | ^$nft --file - | complete)
    if ($applied.exit_code != 0) or ($query.exit_code != 0) {
        print -e "Home-LAN interface synchronization failed; inspect NetworkManager/nftables."
        exit 1
    }
    let shown = (if ($interfaces | is-empty) { "none" } else { $interfaces | str join ", " })
    print $"Home-LAN firewall interfaces: ($shown)"
}
