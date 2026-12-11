#!/usr/bin/env -S nu --no-config-file
# warp-register: registers one device with Cloudflare WARP and stores its MASQUE keys in the secrets file.
# usque registers a new free WARP account, accepting Cloudflare's terms of service, and enrolls a fresh EC key.
# Devices are named by host name. The result goes under warp.<device>: nixos (this laptop) in hosts/nixos.yaml,
# which the laptop's key decrypts at boot for mihomo; redmi (the Android phone) and ipad in users/glom.yaml, which
# only the YubiKey decrypts (mihomo-android reads it there):
#   private_key  the device's EC private key (base64 DER)
#   public_key   Cloudflare's endpoint public key (base64 DER, from usque's PEM)
#   server       the MASQUE endpoint address
#   ipv4, ipv6   the tunnel addresses Cloudflare assigned
# mihomo-render (nixos) and mihomo-android (redmi, ipad) read these fields. Each device gets its own
# registration: one key used on two devices at once makes them fight over the session.
# usque's config file lives in a private tmpfs directory and is deleted. sops writes the whole record in one call
# through stdin, so no value appears in a process listing; it needs the YubiKey (PIN and touch). Only field names
# are printed.
# Usage: warp-register DEVICE [--file SECRETS.yaml] [--force]

const DEVICES = ["nixos" "redmi" "ipad"]
const FIELDS = ["private_key" "public_key" "server" "ipv4" "ipv6"]

# The base64 body of a PEM block: the DER bytes, without the BEGIN and END lines.
def pem-body [pem: string]: nothing -> string {
    $pem | lines | each {|line| $line | str trim } | where {|line| ($line != "") and not ($line | str starts-with "-----") } | str join ""
}

def main [
    device: string # nixos (this laptop's mihomo), redmi or ipad (mihomo-android --device)
    --file: string # secrets file; default hosts/nixos.yaml (nixos) or users/glom.yaml (redmi, ipad) in ~/nixos-secrets/secrets
    --force # replace an existing registration for the device
] {
    if $device not-in $DEVICES {
        error make {msg: $"device must be one of: ($DEVICES | str join ', ')"}
    }
    let default_file = (if $device == "nixos" { "hosts/nixos.yaml" } else { "users/glom.yaml" })
    let secrets = (if $file == null { $"($env.HOME)/nixos-secrets/secrets/($default_file)" } else { $file })
    if not ($secrets | path exists) {
        error make {msg: $"secrets file not found: ($secrets)"}
    }
    # Key names stay plain text in a sops file, so this check needs no decryption.
    let existing = (open --raw $secrets | from yaml | get -o warp | get -o $device)
    if ($existing != null) and (not $force) {
        error make {msg: $"warp.($device) already exists; --force replaces it"}
    }
    let runtime = ($env | get -o XDG_RUNTIME_DIR | default "")
    if $runtime == "" {
        error make {msg: "XDG_RUNTIME_DIR is not set"}
    }
    let dir = ($runtime | path join "warp-register")
    # Leftovers from an interrupted run go first. The directory is private to this user.
    ^rm -rf $dir
    ^mkdir -m 700 $dir
    try {
        let config = ($dir | path join "usque.json")
        let registered = (^usque register --accept-tos --config $config --name $device | complete)
        if $registered.exit_code != 0 {
            error make {msg: $"usque register failed: ($registered.stderr | str trim | lines | last)"}
        }
        let usque = (open --raw $config | from json)
        let record = {
            private_key: ($usque | get -o private_key),
            public_key: (pem-body ($usque | get -o endpoint_pub_key | default "")),
            server: ($usque | get -o endpoint_v4),
            ipv4: ($usque | get -o ipv4),
            ipv6: ($usque | get -o ipv6),
        }
        for field in $FIELDS {
            let value = ($record | get $field)
            if (($value | describe) != "string") or ($value == "") {
                error make {msg: $"usque gave no ($field)"}
            }
        }
        let stored = ($record | to json -r | ^sops set --value-stdin $secrets $"[\"warp\"][\"($device)\"]" | complete)
        if $stored.exit_code != 0 {
            error make {msg: $"sops set failed: ($stored.stderr | str trim)"}
        }
    } catch {|err|
        ^rm -rf $dir
        error make {msg: $err.msg}
    }
    ^rm -rf $dir
    print $"Stored warp.($device): ($FIELDS | str join ', ')"
    if $device == "nixos" {
        print "Next: commit and push nixos-secrets, run `nix flake update nixos-secrets` here, then deploy."
    } else {
        print $"Next: commit and push nixos-secrets, then mihomo-android --interface IFACE --device ($device)"
    }
}
