#!/usr/bin/env -S nu --no-config-file
# mihomo-android: renders the phone profile and serves it once over the Wi-Fi for ClashMetaForAndroid.
# The profile has the host's routes and the three VLESS nodes (hk, sg, us), without subscription nodes.
# mihomo -t checks it, then qrcp serves it on TCP 9001 of the chosen interface. The phone scans the QR code,
# downloads mihomo-android.yaml and imports it. Press q or Ctrl+C once the download is done; the server also
# stops after 10 minutes. The profile holds UUIDs, so it stays in the runtime directory (tmpfs) and is deleted.
# Usage: mihomo-android --interface IFACE [--port 9001] [--file SECRETS.yaml]

const RENDER = "@render@"
const PHONE_BASE = "@phoneBase@"
const MIHOMO = "@mihomo@"
const QRCP = "@qrcp@"
const SOPS = "@sops@"
const REGIONS = ["hk" "sg" "us"]
const FIELDS = ["host" "port" "uuid" "public_key" "short_id" "sni"]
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

# One VLESS value from the host secrets file, as a string. The error names the field, never its value.
def vless-value [data: record, region: string, field: string]: nothing -> string {
    let value = (try { $data | get vless | get $region | get $field } catch { null })
    if (($value | describe) not-in ["string" "int"]) {
        error make {msg: $"vless.($region).($field) is missing or not a single value in the host file"}
    }
    $value | into string
}

def main [
    --interface: string # Wi-Fi interface to serve on, for example wlp4s0 (required)
    --port: int = 9001 # TCP port for qrcp; the host must accept it on that interface
    --file: string # host secrets file; default ~/nixos-secrets/secrets/hosts/nixos.yaml
] {
    if $interface == null {
        error make {msg: "--interface is required, for example --interface wlp4s0"}
    }
    if ($port < 1) or ($port > 65535) {
        error make {msg: "--port must be between 1 and 65535"}
    }
    let secrets = (if $file == null { $"($env.HOME)/nixos-secrets/secrets/hosts/nixos.yaml" } else { $file })
    if not ($secrets | path exists) {
        error make {msg: $"secrets file not found: ($secrets)"}
    }
    let runtime = ($env | get -o XDG_RUNTIME_DIR | default "")
    if $runtime == "" {
        error make {msg: "XDG_RUNTIME_DIR is not set"}
    }
    let ip = (ipv4-of $interface)
    let dir = ($runtime | path join "mihomo-android")
    let out = ($dir | path join "mihomo-android.yaml")

    # Leftovers from an interrupted run go first. The directory is private to this user.
    ^rm -rf $dir
    ^mkdir -m 700 $dir
    try {
        let dec = (^$SOPS decrypt --output-type json $secrets | complete)
        if $dec.exit_code != 0 {
            error make {msg: $"sops could not decrypt ($secrets): ($dec.stderr | str trim)"}
        }
        let data = ($dec.stdout | from json)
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
        let rendered = (^$RENDER --no-subscription --base $PHONE_BASE ...$flags --output $out | complete)
        if $rendered.exit_code != 0 {
            error make {msg: ($rendered.stderr | str trim)}
        }
        let checked = (^$MIHOMO -t -d $dir -f $out | complete)
        if $checked.exit_code != 0 {
            error make {msg: $"mihomo rejected the profile: ($checked.stdout | str trim)"}
        }
        print $"Serving the profile on http://($ip):($port) for a phone on this Wi-Fi."
        print "Scan the QR code. Press q or Ctrl+C once the phone has downloaded mihomo-android.yaml."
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
