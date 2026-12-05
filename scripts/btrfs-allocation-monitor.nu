#!/usr/bin/env -S nu --no-config-file
# btrfs-allocation-monitor: reads Btrfs allocation counters and reports pressure without changing the filesystem.
# Usage: btrfs-allocation-monitor --uuid UUID --state FILE --notify-program PROGRAM [--sysfs-root DIR]

const GIB = 1073741824

def fail [message: string] {
    error make {msg: $message}
}

# Rounds like printf does (the Python original used format specs with the same rounding).
def fixed [value: float, digits: int]: nothing -> string {
    ^printf $"%.($digits)f" $value | str trim
}

# A non-negative integer from a sysfs counter file.
def number [path: string]: nothing -> int {
    let value = (open --raw $path | str trim | into int)
    if $value < 0 {
        fail "Negative filesystem counter"
    }
    $value
}

def allocation [root: string]: nothing -> record {
    # sysfs device sizes use 512-byte sectors; disk_total already includes DUP.
    let device_bytes = (ls ($root | path join "devices") | get name | each {|device| (number ($device | path join "size")) * 512 } | math sum)
    let allocated = (["data" "metadata" "system"] | each {|kind| number ($root | path join "allocation" $kind "disk_total") } | math sum)
    let metadata = ($root | path join "allocation" "metadata")
    let total = (number ($metadata | path join "total_bytes"))
    if (($total == 0) or ($device_bytes == 0)) {
        fail "Filesystem size is zero"
    }
    let used = (number ($metadata | path join "bytes_used"))
    {
        unallocated: ([0 ($device_bytes - $allocated)] | math max),
        metadata_percent: ((100 * $used / $total) | into float),
    }
}

def warnings [metrics: record]: nothing -> list<string> {
    mut result = []
    if $metrics.metadata_percent >= 80 {
        $result = ($result ++ [$"Metadata is (fixed $metrics.metadata_percent 0)% used"])
    }
    if $metrics.unallocated < (10 * $GIB) {
        $result = ($result ++ [$"Device unallocated is (fixed (($metrics.unallocated | into float) / $GIB) 1) GiB"])
    }
    $result
}

def parse-args [args: list<string>]: nothing -> record {
    mut options = {sysfs_root: "/sys/fs/btrfs"}
    mut i = 0
    while $i < ($args | length) {
        let flag = ($args | get $i)
        let value = ($args | get -o ($i + 1))
        if $value == null {
            print -e $"missing value for ($flag)"
            exit 2
        }
        match $flag {
            "--uuid" => { $options = ($options | upsert uuid $value) }
            "--sysfs-root" => { $options = ($options | upsert sysfs_root $value) }
            "--state" => { $options = ($options | upsert state $value) }
            "--notify-program" => { $options = ($options | upsert notify_program $value) }
            _ => {
                print -e $"unknown argument: ($flag)"
                exit 2
            }
        }
        $i = $i + 2
    }
    for key in ["uuid" "state" "notify_program"] {
        if not ($key in ($options | columns)) {
            print -e $"the --($key | str replace '_' '-') option is required"
            exit 2
        }
    }
    $options
}

def --wrapped main [...args: string] {
    let options = (parse-args $args)
    let state = $options.state
    try {
        let metrics = (allocation ($options.sysfs_root | path join $options.uuid))
        let messages = (warnings $metrics)
        print ($metrics | to json)
        if ($messages | is-empty) {
            ^rm -f $state
            exit 0
        }
        let message = ($messages | str join "; ")
        print $"Btrfs allocation warning: ($message)"
        let previous = (if ($state | path exists) { open --raw $state | from json } else { {} })
        let now = (((date now | into int) / 1000000000) | into float)
        let previous_time = ($previous | get -o time | default 0)
        if (($previous | get -o message | default "") == $message) and (($now - $previous_time) < 86400) {
            exit 0
        }
        # Without a desktop bus the journal remains the alert, and a later run retries delivery rather than
        # recording a notification that was not sent.
        let uid = (^id -u | str trim)
        if ($"/run/user/($uid)/bus" | path exists) {
            let sent = (^$options.notify_program --urgency=critical "Btrfs allocation warning" $"($message). Review docs/recovery.md before reclaiming space." | complete)
            if $sent.exit_code == 0 {
                {message: $message, time: $now} | to json | save -f --raw $state
            }
        }
        exit 0
    } catch {
        print -e "Btrfs allocation counters/state could not be read; inspect this service."
        exit 1
    }
}
