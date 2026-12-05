# mac-mini-connect: starts the SMB mount and waits until it answers, waking the Mac mini meanwhile.
# The credential is unlocked once, here in the foreground, never from the restarting mount service.
# @mountPoint@ and @unlock@ (the user-credentials package) are filled in by Nix.

def main [] {
    let mount_point = "@mountPoint@"
    let service = "mac-mini-smb.service"
    if (^systemctl --user cat $service | complete | get exit_code) != 0 {
        print -e $"mac-mini-connect: ($service) is not installed"
        exit 1
    }
    # Already-active connections need no new decryption.
    if (^systemctl --user is-active --quiet $service | complete | get exit_code) != 0 {
        ^"@unlock@" unlock-smb
    }
    ^mkdir -p $mount_point
    mut attempt = 0
    loop {
        if ($attempt mod 10) == 0 {
            # Wake both the wired and the Wi-Fi interface when the Mac is sleeping.
            ^wol --host=192.168.50.255 "1c:f6:4c:59:e6:ea" "1c:f6:4c:5b:cd:2f" | complete | ignore
        }
        if (^systemctl --user is-active --quiet $service | complete | get exit_code) != 0 {
            ^systemctl --user reset-failed $service | complete | ignore
            ^systemctl --user start --no-block $service | complete | ignore
        }
        let mount_type = (^findmnt -rn -o FSTYPE --target $mount_point | complete | get stdout | str trim)
        if ($mount_type == "fuse.rclone") and ((^timeout "--kill-after=2s" "15s" df -P -- $mount_point | complete | get exit_code) == 0) {
            print $mount_point
            exit 0
        }
        $attempt = $attempt + 1
        if ($attempt mod 10) == 0 {
            # Recreate a mounted but unhealthy rclone session before retrying.
            ^systemctl --user restart --no-block $service | complete | ignore
        }
        sleep 3sec
    }
}
