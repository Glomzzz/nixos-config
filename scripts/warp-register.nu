#!/usr/bin/env -S nu --no-config-file
# warp-register: registers one device with Cloudflare WARP and stores its MASQUE keys in the secrets file.
# usque registers a new free WARP account, accepting Cloudflare's terms of service, and enrolls a fresh EC key.
# With --team it enrolls the device in the Zero Trust organization instead, which is what reaches the private
# routes behind the Mac mini's tunnel (*.route.glomzzz.com). The team token comes from the organization's
# enrollment page, https://<team>.cloudflareaccess.com/warp: after logging in, the browser console command
#   document.querySelector("meta[http-equiv='refresh']").content.split("token=")[1]
# prints it. It expires within minutes. The script reads it at a hidden prompt (or from the first line of stdin). usque only
# takes it as an argument (--jwt), so it is visible in this machine's process list while usque runs. Afterwards
# the script asks Cloudflare for the registration and refuses to store it unless the account type is "team"; if
# that request fails it stores the record and says the type was not confirmed.
# Devices are named by host name. The result goes under warp.<device>. A machine that runs mihomo (nixos, the
# laptop; geekpro, the desktop) gets its registration in its own hosts/<host>.yaml, which that host's key decrypts
# at boot. redmi (the Android phone) and ipad have no host file, so they go in users/glom.yaml, which only the
# YubiKey decrypts (mihomo-android reads it there):
#   private_key  the device's EC private key (base64 DER)
#   public_key   Cloudflare's endpoint public key (base64 DER, from usque's PEM)
#   server       the MASQUE endpoint address
#   ipv4, ipv6   the tunnel addresses Cloudflare assigned
# mihomo-render (nixos) and mihomo-android (redmi, ipad) read these fields. Each device gets its own
# registration: one key used on two devices at once makes them fight over the session.
# usque's config file lives in a private tmpfs directory and is deleted. sops writes the whole record in one call
# through stdin, so no value appears in a process listing; it needs the YubiKey (PIN and touch). Only field names
# are printed.
# Usage: warp-register DEVICE [--team] [--file SECRETS.yaml] [--force]

# The devices without a host file of their own. Every other device name is a host, and its registration goes in
# hosts/<device>.yaml.
const PERSONAL_DEVICES = ["redmi" "ipad"]
const FIELDS = ["private_key" "public_key" "server" "ipv4" "ipv6"]
# The registration API path and client headers usque itself uses.
const REG_API = "https://api.cloudflareclient.com/v0a4471/reg"
const CLIENT_HEADERS = ["User-Agent: WARP for Android" "CF-Client-Version: a-6.35-4471"]

# The account type of a fresh registration ("team" or "free"), or null when Cloudflare cannot be asked. The
# bearer token goes to curl on stdin, never as an argument.
def account-type [usque: record]: nothing -> any {
    let id = ($usque | get -o id)
    let token = ($usque | get -o access_token)
    if (($id | describe) != "string") or (($token | describe) != "string") { return null }
    let headers = ($CLIENT_HEADERS | each {|header| ["-H" $header] } | flatten)
    let reply = ($"Authorization: Bearer ($token)\n" | ^curl -sS --max-time 20 -H @- ...$headers $"($REG_API)/($id)" | complete)
    if $reply.exit_code != 0 { return null }
    try { $reply.stdout | from json | get -o account.account_type } catch { null }
}

# The base64 body of a PEM block: the DER bytes, without the BEGIN and END lines.
def pem-body [pem: string]: nothing -> string {
    $pem | lines | each {|line| $line | str trim } | where {|line| ($line != "") and not ($line | str starts-with "-----") } | str join ""
}

def main [
    device: string # a host that runs mihomo (nixos, geekpro), or redmi/ipad (mihomo-android --device)
    --file: string # secrets file; default hosts/<device>.yaml, or users/glom.yaml (redmi, ipad) in ~/nixos-secrets/secrets
    --force # replace an existing registration for the device
    --team # enroll in the Zero Trust organization with a team token (asked for, not echoed)
] {
    # A host's registration belongs in the file that host's mihomo reads warp.<hostname> from at boot, so the
    # device name has to be that host's hostname; the check also rejects a mistyped device.
    let host_file = ($env.HOME | path join "nixos-secrets/secrets/hosts" $"($device).yaml")
    if ($device not-in $PERSONAL_DEVICES) and not ($host_file | path exists) {
        error make {msg: $"device must be one of: ($PERSONAL_DEVICES | str join ', '), or a host file: ($host_file)"}
    }
    let default_file = (if ($host_file | path exists) { $"hosts/($device).yaml" } else { "users/glom.yaml" })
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
    let jwt = (if $team {
        # A terminal gets a hidden prompt; otherwise the first line of stdin is the token.
        let token = (if (is-terminal --stdin) {
            let typed = (input -s "Zero Trust team token: ")
            print ""
            $typed
        } else {
            ^head -n 1
        } | str trim)
        if $token == "" { error make {msg: "no team token given"} }
        ["--jwt" $token]
    } else {
        []
    })
    let dir = ($runtime | path join "warp-register")
    # Leftovers from an interrupted run go first. The directory is private to this user.
    ^rm -rf $dir
    ^mkdir -m 700 $dir
    try {
        let config = ($dir | path join "usque.json")
        let registered = (^usque register --accept-tos --config $config --name $device ...$jwt | complete)
        if $registered.exit_code != 0 {
            error make {msg: $"usque register failed: ($registered.stderr | str trim | lines | last)"}
        }
        let usque = (open --raw $config | from json)
        let kind = (if $team { account-type $usque } else { null })
        if $team and ($kind != null) and ($kind != "team") {
            error make {msg: $"Cloudflare registered a ($kind) account, not a team one; remove the device ($device) in the Zero Trust dashboard if it appears there"}
        }
        if $team and ($kind == null) {
            print -e "Warning: could not ask Cloudflare for the account type; storing the registration unconfirmed"
        }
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
    print $"Stored warp.($device)(if $team { ' (team)' } else { '' }): ($FIELDS | str join ', ')"
    if $device not-in $PERSONAL_DEVICES {
        print $"Next: commit and push nixos-secrets, update the nixos-secrets pin in ($device)'s flake, then deploy there."
    } else {
        print $"Next: commit and push nixos-secrets, then mihomo-android --interface IFACE --device ($device)"
    }
}
