#!/usr/bin/env -S nu --no-config-file
# Print the VLESS+REALITY share link for one region, built from secrets/shared/nodes.yaml.
# Usage: vless-url [--region hk|sg|us] [--file PATH]
# Reads vless.<region>.{host,port,uuid,public_key,short_id,sni}: the fields mihomo renders.
# The link contains the UUID, so treat its output as a credential.
# Errors name a field, never its value.

const REGIONS = ["hk" "sg" "us"]
const UUID_RE = '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
const HOST_RE = '^[A-Za-z0-9._:-]+$'
const SNI_RE = '^[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?(?:\.[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?)*$'
# An X25519 public key is 32 bytes, which is 43 characters in unpadded base64url.
const PUBLIC_KEY_RE = '^[A-Za-z0-9_-]{43}$'
# Even-length hex, at most 16 characters.
const SHORT_ID_RE = '^(?:[0-9a-fA-F]{2}){0,8}$'
# Must match REALITY_FINGERPRINT in modules/shared/mihomo/render.nu.
const FINGERPRINT = "chrome"

# Returns one scalar from the decrypted file as a string. Errors name the path, never the value.
def scalar-field [data: record, path: string] {
    let value = ($path | split row "." | reduce --fold $data {|part, node|
        if ($node | describe | str starts-with "record") { $node | get -o $part } else { null }
    })
    if ($value | describe) not-in ["string" "int"] {
        error make {msg: $"($path) is missing or not a single value in the nodes file"}
    }
    $value | into string
}

def main [
    --region: string = "us" # hk, sg or us
    --file: string # nodes file; default ~/nixos-secrets/secrets/shared/nodes.yaml
] {
    if $region not-in $REGIONS {
        error make {msg: $"--region must be one of: ($REGIONS | str join ', ')"}
    }
    let path = if $file == null {
        $"($env.HOME)/nixos-secrets/secrets/shared/nodes.yaml"
    } else {
        $file
    }
    if not ($path | path exists) {
        error make {msg: $"secrets file not found: ($path)"}
    }

    let dec = (^sops decrypt --output-type json $path | complete)
    if $dec.exit_code != 0 {
        error make {msg: $"sops could not decrypt ($path): ($dec.stderr | str trim)"}
    }
    let data = ($dec.stdout | from json)
    let base = $"vless.($region)"

    let host = (scalar-field $data $"($base).host")
    if not ($host =~ $HOST_RE) { error make {msg: $"($base).host is malformed"} }
    let port_text = (scalar-field $data $"($base).port")
    let port = (try { $port_text | into int } catch { error make {msg: $"($base).port is not a number"} })
    if ($port < 1) or ($port > 65535) { error make {msg: $"($base).port is out of range"} }
    let uuid = (scalar-field $data $"($base).uuid")
    if not ($uuid =~ $UUID_RE) { error make {msg: $"($base).uuid is malformed"} }
    let public_key = (scalar-field $data $"($base).public_key")
    if not ($public_key =~ $PUBLIC_KEY_RE) { error make {msg: $"($base).public_key is malformed"} }
    let short_id = (scalar-field $data $"($base).short_id")
    if not ($short_id =~ $SHORT_ID_RE) { error make {msg: $"($base).short_id is malformed"} }
    let sni = (scalar-field $data $"($base).sni")
    if not ($sni =~ $SNI_RE) { error make {msg: $"($base).sni must be a bare hostname"} }

    # IPv6 literals need brackets in a URL.
    let authority = if ($host | str contains ":") { $"[($host)]:($port)" } else { $"($host):($port)" }
    print $"vless://($uuid)@($authority)?encryption=none&flow=xtls-rprx-vision&security=reality&sni=($sni)&fp=($FINGERPRINT)&pbk=($public_key)&sid=($short_id)&type=tcp&headerType=none#vless-($region)"
}
