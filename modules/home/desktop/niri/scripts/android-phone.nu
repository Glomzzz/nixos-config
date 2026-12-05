# android-phone: mounts an Android phone over MTP with aft-mtp-mount, or unmounts it.
# The Nix expression fills in /tmp/nutest/al/mnt and /tmp/nutest/al/bin/fusermount3.
let mount_point = "@mountPoint@"
let fusermount3 = "@fusermount3@"

def report-error [message: string] {
    print -e ("android-phone: " + $message)
    try { ^notify-send --urgency=critical "Android phone" $message | complete | ignore } catch { }
}

# The filesystem type at the mount point, or "" when nothing is mounted there.
def mount-type []: nothing -> string {
    let r = (^findmnt -rn --mountpoint $mount_point -o FSTYPE | complete)
    if $r.exit_code == 0 { $r.stdout | str trim } else { "" }
}

def is-mounted []: nothing -> bool {
    (^mountpoint -q -- $mount_point | complete | get exit_code) == 0
}

def mount-phone [] {
    ^mkdir -p $mount_point
    let current = (mount-type)
    if $current != "" {
        if $current != "fuse.aft-mtp-mount" {
            report-error $"Refusing to replace unexpected filesystem: ($current)"
            exit 1
        }
        if (is-mounted) { exit 0 }
        if (^$fusermount3 -u -z $mount_point | complete | get exit_code) != 0 {
            report-error "Could not detach the disconnected phone mount."
            exit 1
        }
    }

    let leftovers = (^find $mount_point -mindepth 1 -maxdepth 1 -print -quit | complete | get stdout | str trim)
    if $leftovers != "" {
        report-error $"The mount directory is not empty: ($mount_point)"
        exit 1
    }

    let mounted = (^aft-mtp-mount $mount_point | complete)
    if $mounted.exit_code != 0 {
        report-error "Could not mount the phone. Unlock it and select File transfer (MTP)."
        let output = (($mounted.stdout + $mounted.stderr) | str trim --right)
        if $output != "" { print -e $output }
        ^rmdir $mount_point | complete | ignore
        exit 1
    }

    if not (is-mounted) {
        report-error "The MTP mount exited without mounting the phone."
        ^rmdir $mount_point | complete | ignore
        exit 1
    }
}

def unmount-phone [] {
    let current = (mount-type)
    if $current == "" {
        ^rmdir $mount_point | complete | ignore
        exit 0
    }
    if $current != "fuse.aft-mtp-mount" {
        report-error $"Refusing to unmount unexpected filesystem: ($current)"
        exit 1
    }
    if (^$fusermount3 -u $mount_point | complete | get exit_code) != 0 {
        if (is-mounted) {
            report-error "The phone is busy. Close other programs using it and try again."
            exit 1
        }
        if (^$fusermount3 -u -z $mount_point | complete | get exit_code) != 0 {
            report-error "Could not detach the disconnected phone mount."
            exit 1
        }
    }
    ^rmdir $mount_point | complete | ignore
    try { ^notify-send "Android phone" "Unmounted; it is safe to disconnect." | complete | ignore } catch { }
}

def main [action?: string] {
    let act = (if ($action == null) or ($action == "") { "mount" } else { $action })
    match $act {
        "mount" => { mount-phone }
        "unmount" => { unmount-phone }
        _ => {
            print -e "Usage: android-phone [mount|unmount]"
            exit 2
        }
    }
}



<system-reminder>
Housekeeping: 46 spent tool outputs (~36k tokens) are reclaimable. Stamp each output with ctx_reduce as soon as you've taken what you need from it; don't wait for the task to finish.
oldest reclaimable: §1049§ fabric_exec · §1051§ fabric_exec · §1053§ fabric_exec · §1055§ fabric_exec.
</system-reminder>