#!/usr/bin/env -S nu --no-config-file
# mihomo-android: renders the phone profile and serves it once over the Wi-Fi for a mihomo client
# (ClashMetaForAndroid on the phone, Clash Mi on the iPad), or, with --core concord, for FlClash (Concord core) on
# the Android phone. There is no Concord build for iOS, so the iPad stays on the mihomo profile.
# The profile has the host's routes and the three VLESS nodes (hk, sg, us, from shared/nodes.yaml), without
# subscription nodes. When the device has a WARP registration (warp.<device>.* in users/glom.yaml, from
# warp-register), it also gets that device's warp node; each device has its own registration, so they do not share
# keys. Both files need the YubiKey; users/glom.yaml is decrypted only when the device is registered there.
# The phone has no system tailscaled, so the profile also carries mihomo's own tailscale node (x-tailnet in
# base-android.nix), named after the device in the tailnet: the tailnet ranges and the names listed there
# reach it, the rest of the rules are untouched. It logs in with an interactive URL once, and no auth key goes
# into the profile; set
# TAILSCALE_AUTHKEY=tskey-... in the environment only if that URL never shows up in the client's log.
# mihomo -t (concord -t --android for --core concord, which also refuses any warning above info) checks it, then
# qrcp serves it on TCP 9001 of the chosen interface. The device scans the QR code,
# downloads mihomo-<device>.yaml (concord-<device>.yaml) and imports it. Press q or Ctrl+C once the download is done; the server also
# stops after 10 minutes. The profile holds UUIDs and keys, so it stays in the runtime directory (tmpfs) and is
# deleted.
# Usage: mihomo-android --interface IFACE [--device redmi|ipad] [--core mihomo|concord] [--port 9001]
#        [--nodes-file NODES.yaml] [--user-file USER.yaml]

const RENDER = "@render@"
const PHONE_BASE = "@phoneBase@"
const MIHOMO = "@mihomo@"
const CONCORD_CHECK = "@concordCheck@"
const CONCORD = "@concord@"
const CORES = ["mihomo" "concord"]
const QRCP = "@qrcp@"
const SOPS = "@sops@"
const REGIONS = ["hk" "sg" "us"]
const FIELDS = ["host" "port" "uuid" "public_key" "short_id" "sni"]
const DEVICES = ["redmi" "ipad"]
const WARP_FIELDS = ["private_key" "public_key" "server" "ipv4" "ipv6"]
const WAIT_SECONDS = 600

# The IPv4 address of an interface. The error names the interface, never a secret.
def ipv4-of [iface: string]: nothing -> string {
    let info = (^ip -4 -j addr show dev $iface | complete)
    if $info.exit_code != 0 {
        error make {msg: $"no network interface named ($iface)"}
    }
    let addrs = ($info.stdout | from json | get 0.addr_info | get -o local | compact)
    if ($addrs | is-empty) {
        error make {msg: $"($iface) has no IPv4 address"}
    }
    $addrs | first
}

# One VLESS value from the nodes file, as a string. The error names the field, never its value.
def vless-value [data: record, region: string, field: string]: nothing -> string {
    let value = (try { $data | get vless | get $region | get $field } catch { null })
    if (($value | describe) not-in ["string" "int"]) {
        error make {msg: $"vless.($region).($field) is missing or not a single value in the nodes file"}
    }
    $value | into string
}

# One WARP value for the device, as a string. The error names the field, never its value.
def warp-value [warp: record, device: string, field: string]: nothing -> string {
    let value = ($warp | get -o $field)
    if (($value | describe) != "string") or ($value == "") {
        error make {msg: $"warp.($device).($field) is missing or not a single value in the user file"}
    }
    $value
}

# A whole sops file, decrypted. The error names the file, never a value.
def decrypt [file: string]: nothing -> record {
    let dec = (^$SOPS decrypt --output-type json $file | complete)
    if $dec.exit_code != 0 {
        error make {msg: $"sops could not decrypt ($file): ($dec.stderr | str trim)"}
    }
    $dec.stdout | from json
}

def main [
    --interface: string # Wi-Fi interface to serve on, for example wlp4s0 (required)
    --device: string = "redmi" # redmi (the Android phone) or ipad: picks the device's WARP registration and the file name
    --core: string = "mihomo" # mihomo (ClashMetaForAndroid, Clash Mi) or concord (FlClash; not for the iPad)
    --port: int = 9001 # TCP port for qrcp; the host must accept it on that interface
    --nodes-file: string # VLESS nodes; default ~/nixos-secrets/secrets/shared/nodes.yaml
    --user-file: string # WARP registrations of the phone and iPad; default ~/nixos-secrets/secrets/users/glom.yaml
] {
    if $interface == null {
        error make {msg: "--interface is required, for example --interface wlp4s0"}
    }
    if $device not-in $DEVICES {
        error make {msg: $"--device must be one of: ($DEVICES | str join ', ')"}
    }
    if $core not-in $CORES {
        error make {msg: $"--core must be one of: ($CORES | str join ', ')"}
    }
    if ($core == "concord") and ($device == "ipad") {
        error make {msg: "Concord has no iOS build: the ipad stays on --core mihomo (Clash Mi)"}
    }
    if ($port < 1) or ($port > 65535) {
        error make {msg: "--port must be between 1 and 65535"}
    }
    let nodes = (if $nodes_file == null { $"($env.HOME)/nixos-secrets/secrets/shared/nodes.yaml" } else { $nodes_file })
    let user = (if $user_file == null { $"($env.HOME)/nixos-secrets/secrets/users/glom.yaml" } else { $user_file })
    for f in [$nodes $user] {
        if not ($f | path exists) {
            error make {msg: $"secrets file not found: ($f)"}
        }
    }
    # Key names stay plain text in a sops file, so this check needs no decryption.
    let registered = ((open --raw $user | from yaml | get -o warp | get -o $device) != null)
    let runtime = ($env | get -o XDG_RUNTIME_DIR | default "")
    if $runtime == "" {
        error make {msg: "XDG_RUNTIME_DIR is not set"}
    }
    let ip = (ipv4-of $interface)
    let dir = ($runtime | path join "mihomo-android")
    let out = ($dir | path join $"($core)-($device).yaml")

    # Leftovers from an interrupted run go first. The directory is private to this user.
    ^rm -rf $dir
    ^mkdir -m 700 $dir
    try {
        let data = (decrypt $nodes)
        mut flags = []
        for region in $REGIONS {
            for field in $FIELDS {
                let path = ($dir | path join $"($region)-($field)")
                vless-value $data $region $field | save -f --raw $path
                ^chmod 600 $path
                let flag = $"--vless-($region)-($field | str replace -a '_' '-')-file"
                $flags = ($flags ++ [$flag $path])
            }
        }
        if not $registered {
            print $"No WARP registration for ($device); the profile has no warp node. Run warp-register ($device) to add one."
        } else {
            let warp = (decrypt $user | get -o warp | get -o $device | default {})
            for field in $WARP_FIELDS {
                let path = ($dir | path join $"warp-($field)")
                warp-value $warp $device $field | save -f --raw $path
                ^chmod 600 $path
                $flags = ($flags ++ [$"--warp-($field | str replace -a '_' '-')-file" $path])
            }
        }
        # Interactive login is the default: no key is stored anywhere. TAILSCALE_AUTHKEY skips it, and the key then
        # reaches the renderer as a 0600 file in the temporary directory, never on the command line.
        mut tailnet = ["--tailnet-hostname" $device]
        let authKey = ($env | get -o TAILSCALE_AUTHKEY | default "")
        if $authKey != "" {
            let keyPath = ($dir | path join "tailscale-auth-key")
            $authKey | save -f --raw $keyPath
            ^chmod 600 $keyPath
            $tailnet = ($tailnet ++ ["--tailscale-auth-key-file" $keyPath])
        }
        let rendered = (^$RENDER --core $core --no-subscription --base $PHONE_BASE ...$flags ...$tailnet --output $out | complete)
        if $rendered.exit_code != 0 {
            error make {msg: ($rendered.stderr | str trim)}
        }
        if $core == "concord" {
            let checked = (^$CONCORD_CHECK $out --concord $CONCORD --android | complete)
            if $checked.exit_code != 0 {
                error make {msg: $"concord rejected the profile: ($checked.stderr | str trim)"}
            }
        } else {
            let checked = (^$MIHOMO -t -d $dir -f $out | complete)
            if $checked.exit_code != 0 {
                error make {msg: $"mihomo rejected the profile: ($checked.stdout | str trim)"}
            }
        }
        print $"Serving the profile on http://($ip):($port) for a phone on this Wi-Fi."
        print $"Scan the QR code. Press q or Ctrl+C once the ($device) has downloaded ($core)-($device).yaml."
        if $core == "concord" {
            # FlClash drops the profile's mesh section and uses its own Tailscale settings; without them the tailnet
            # group's TAILSCALE member is unknown and the profile fails to load.
            print "FlClash ignores the profile's tailnet settings: turn on Tailscale in the app (enable, device name, sign in) before starting this profile."
        }
        # --foreground keeps qrcp in the terminal's foreground process group. Without it, qrcp is stopped
        # (SIGTTIN) on its first keyboard read, and the server stops answering.
        do -i { ^timeout --foreground $WAIT_SECONDS $QRCP send --interface $interface --bind $ip --port $port $out }
        if $env.LAST_EXIT_CODE == 124 {
            print "The server stopped after 10 minutes."
        }
    } catch {|err|
        ^rm -rf $dir
        error make {msg: $err.msg}
    }
    ^rm -rf $dir
    print "Deleted the rendered profile."
}
