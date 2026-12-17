# mac-mini-smb-mount: mounts the Mac mini SMB share through rclone, as a systemd user service.
# The LAN is tried first (mDNS, then the known address) and Tailscale is the fallback. The
# obscured password comes from systemd credentials. @mountPoint@ and @fusermount3@ are filled in by Nix.

# The first IPv4 address in getent output outside the Tailscale 100. range (the awk filter).
def first-public-ipv4 [output: string]: nothing -> string {
    $output
    | lines
    | each {|line| $line | str trim | split row -r '\s+' | first }
    | where {|addr| ($addr != "") and (not ($addr | str starts-with "100.")) }
    | get -o 0
    | default ""
}

def first-line [output: string]: nothing -> string {
    $output | lines | get -o 0 | default "" | str trim
}

# A candidate is usable when the kernel routes it directly on the LAN: not via a gateway and not over tailscale0.
def lan-route-ok [address: string]: nothing -> bool {
    let route = (^ip -4 route get $address | complete | get stdout | str trim)
    ($route != "") and (not ($route | str contains " via ")) and (not ($route | str contains " dev tailscale0 "))
}

# A credential field that must be a non-empty string (jq -er in the original).
def required-field [record: record, key: string]: nothing -> string {
    let value = ($record | get -o $key)
    if (($value | describe) != "string") or ($value | is-empty) {
        print -e $"mac-mini-smb-mount: ($key) is missing from the credentials"
        exit 1
    }
    $value
}

def main [] {
    let mount_point = "@mountPoint@"
    let fusermount3 = "@fusermount3@"
    let directory = ($env | get -o CREDENTIALS_DIRECTORY | default "")
    if $directory == "" {
        print -e "mac-mini-smb-mount: CREDENTIALS_DIRECTORY: systemd credentials are required"
        exit 1
    }
    let credentials = ($directory | path join "smb.json")

    ^mkdir -p $mount_point

    if (^mountpoint -q -- $mount_point | complete | get exit_code) == 0 {
        let mount_type = (^findmnt -rn -o FSTYPE --target $mount_point | str trim)
        if $mount_type != "fuse.rclone" {
            print -e $"mac-mini-smb-mount: refusing to replace ($mount_type) at ($mount_point)"
            exit 1
        }
        ^$fusermount3 -u -z $mount_point
    }

    if (^test -r $credentials | complete | get exit_code) != 0 {
        print -e $"mac-mini-smb-mount: credentials are not readable: ($credentials)"
        exit 1
    }

    # LAN first: mDNS (capped at 2 s; an unanswered name takes getent about 15 s), then the known
    # home address. Tailscale is the fallback.
    let mdns_ip = (first-public-ipv4 (^timeout 2 getent ahostsv4 mac-mini.local | complete | get stdout))
    mut smb_host = ""
    for candidate in [$mdns_ip "192.168.1.4"] {
        if ($candidate != "") and (lan-route-ok $candidate) and ((^nc -n -z -w 3 $candidate 445 | complete | get exit_code) == 0) {
            $smb_host = $candidate
            break
        }
    }
    if $smb_host == "" {
        $smb_host = (first-line (^tailscale ip -4 mac-mini | complete | get stdout))
    }
    if $smb_host == "" {
        $smb_host = "mac-mini"
    }
    print $"mac-mini-smb-mount: using SMB host ($smb_host)"

    let xdg_cache = ($env | get -o XDG_CACHE_HOME | default "")
    let cache_base = (if $xdg_cache != "" { $xdg_cache } else { $"($env.HOME)/.cache" })
    let cache_root = ($cache_base | path join "rclone" "mac-mini")
    ^mkdir -p $cache_root

    # The obscured value must stay stable across restarts (rclone's VFS cache identity depends on
    # it), so it is read from the encrypted credential file and never regenerated here.
    let creds = (open --raw $credentials | from json)
    let username = (required-field $creds "username")
    let obscured = (required-field $creds "obscured_password")

    let rclone_args = ["mount" "macmini:glom" $mount_point "--config" "/dev/null" "--attr-timeout" "1s" "--contimeout" "10s" "--daemon-timeout" "10s" "--dir-cache-time" "30s" "--log-level" "NOTICE" "--log-systemd" "--low-level-retries" "2" "--multi-thread-streams" "0" "--poll-interval" "0" "--retries" "1" "--smb-idle-timeout" "5m" "--timeout" "1m" "--transfers" "1" "--vfs-cache-mode" "full" "--cache-dir" $cache_root "--vfs-cache-max-age" "24h" "--vfs-cache-max-size" "10Gi" "--vfs-write-back" "5s" "--volname" "mac-mini"]

    with-env {RCLONE_CONFIG_MACMINI_TYPE: "smb", RCLONE_CONFIG_MACMINI_HOST: $smb_host, RCLONE_CONFIG_MACMINI_USER: $username, RCLONE_CONFIG_MACMINI_PASS: $obscured} {
        ^rclone ...$rclone_args
    }
}
