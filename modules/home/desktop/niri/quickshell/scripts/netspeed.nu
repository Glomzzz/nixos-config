# Quickshell netspeed helper: download and upload rate on two lines, with a link tooltip.
# Runs until Quickshell stops it: one JSON line per interval.

# Virtual interfaces are excluded from BOTH the byte counters and the link lookup, using the same list,
# so the rate and the tooltip always describe the same set of interfaces. tailscale is in the list
# because its counters double-count traffic that already passed through the physical link.
const EXCLUDE = '^(lo|docker|veth|br-|virbr|vnet|tun|tap|wg|zt|tailscale)'

# Sums receive and transmit bytes over the non-virtual interfaces in /proc/net/dev.
def sample []: nothing -> record {
    mut rx = 0
    mut tx = 0
    for line in (open --raw /proc/net/dev | lines | skip 2) {
        let parts = ($line | split row ':')
        if (($parts | length) < 2) { continue }
        if (($parts.0 | str trim) =~ $EXCLUDE) { continue }
        let fields = ($parts.1 | str trim | split row -r '\s+')
        $rx = $rx + ($fields.0 | into int)
        $tx = $tx + ($fields.8 | into int)
    }
    {rx: $rx, tx: $tx}
}

# Scales a byte rate until the magnitude is below 99.95, so the printed value never grows a third digit.
# Units run to EB, so the counter, not the end of the list, stops the scaling.
def scale [bytes: int]: nothing -> record {
    let units = ["B", "KB", "MB", "GB", "TB", "PB", "EB"]
    mut value = ($bytes | into float)
    mut i = 0
    while (($value >= 99.95) and ($i < 6)) {
        $value = $value / 1024
        $i = $i + 1
    }
    # coreutils printf rounds exact ties to even, as the bash original's printf does.
    let magnitude = (^printf '%.1f' ($value | into string) | str trim)
    {magnitude: $magnitude, unit: ($units | get $i)}
}

# The magnitude is right-aligned in 4 columns and the unit in 2, with a literal space between them.
def pad [magnitude: string, unit: string]: nothing -> string {
    let m = ($magnitude | fill -w 4 -a right)
    let u = ($unit | fill -w 2 -a right)
    $"($m) ($u)"
}

# Runs nmcli and returns its stdout. A missing or failing nmcli gives "", as the bash version hides stderr.
def nmcli-out [args: list<string>]: nothing -> string {
    try { ^nmcli ...$args | complete | get stdout } catch { "" }
}

# First connected physical device, in NetworkManager's own priority order: {dev, type}.
def primary []: nothing -> record {
    let rows = (nmcli-out ["-t", "-f", "DEVICE,TYPE,STATE", "device", "status"] | lines | each {|l| $l | split row ':' })
    let hits = ($rows | where {|f| (($f | length) >= 3) and (not (($f | get 0) =~ $EXCLUDE)) and (($f | get 1) != "wifi-p2p") and (($f | get 2) == "connected") })
    if ($hits | is-empty) { return {dev: "", type: ""} }
    let f = ($hits | first)
    {dev: ($f | get 0), type: ($f | get 1)}
}

def unescape [s: string]: nothing -> string {
    $s | str replace -a '\:' ':'
}

# One nmcli device field, unescaped. nmcli -g escapes colons inside values.
def devfield [field: string, dev: string]: nothing -> string {
    let line = (nmcli-out ["-g", $field, "device", "show", $dev] | lines | get -o 0 | default "")
    unescape $line
}

# The active access point of a Wi-Fi device: {signal, rate, ssid}. The SSID is still escaped.
# Fields are split on colons, and the SSID is rejoined from the fields after RATE.
def wifi-ap [dev: string]: nothing -> record {
    let rows = (nmcli-out ["-g", "ACTIVE,SIGNAL,RATE,SSID", "device", "wifi", "list", "ifname", $dev, "--rescan", "no"] | lines | each {|l| $l | split row ':' })
    let hits = ($rows | where {|f| ($f | get -o 0 | default "") == "yes" })
    if ($hits | is-empty) { return {signal: "", rate: "", ssid: ""} }
    let f = ($hits | first)
    {
        signal: ($f | get -o 1 | default ""),
        rate: ($f | get -o 2 | default ""),
        ssid: ($f | skip 3 | str join ":"),
    }
}

# Labels share one width, so the values start in the same column.
def row [label: string, value: string]: nothing -> string {
    let key = (($label + ":") | fill -w 10)
    $"($key) ($value)"
}

# What the link is connected through. It does not repeat the rates, which the label shows.
def conninfo []: nothing -> string {
    let p = (primary)
    if $p.dev == "" { return "Disconnected" }
    let name = (devfield "GENERAL.CONNECTION" $p.dev)
    let addr = (devfield "IP4.ADDRESS" $p.dev)
    let gw = (devfield "IP4.GATEWAY" $p.dev)
    mut rows = []
    if $p.type == "ethernet" {
        $rows = ($rows | append (row "Link" "Ethernet"))
        if $name != "" { $rows = ($rows | append (row "Profile" $name)) }
    } else if $p.type == "wifi" {
        let ap = (wifi-ap $p.dev)
        let ssid = (unescape $ap.ssid)
        let network = (if $ssid != "" { $ssid } else if $name != "" { $name } else { "unknown" })
        $rows = ($rows | append (row "Link" "Wi-Fi"))
        $rows = ($rows | append (row "Network" $network))
        if $ap.signal != "" { $rows = ($rows | append (row "Signal" $"($ap.signal)%")) }
        if $ap.rate != "" { $rows = ($rows | append (row "Rate" $ap.rate)) }
    } else {
        $rows = ($rows | append (row "Link" $p.type))
        if $name != "" { $rows = ($rows | append (row "Profile" $name)) }
    }
    $rows = ($rows | append (row "Interface" $p.dev))
    if $addr != "" { $rows = ($rows | append (row "IPv4" $addr)) }
    if $gw != "" { $rows = ($rows | append (row "Gateway" $gw)) }
    $rows | str join "\n"
}

def main [] {
    let interval = ($env | get -o INTERVAL | default "1" | into int)
    # The link does not change every second and each refresh costs several nmcli calls, so the
    # tooltip is re-read every fifth tick. It is primed before the loop so the first line has one.
    let tooltip_every = 5
    mut tip = (conninfo)
    mut ticks = 0
    mut prev = (sample)
    loop {
        sleep ($interval * 1sec)
        let cur = (sample)
        let down = ((($cur.rx - $prev.rx) / $interval) | into int)
        let up = ((($cur.tx - $prev.tx) / $interval) | into int)
        $prev = $cur
        $ticks = $ticks + 1
        if $ticks >= $tooltip_every {
            $tip = (conninfo)
            $ticks = 0
        }
        let d = (scale $down)
        let u = (scale $up)
        let label_down = (pad $d.magnitude $d.unit)
        let label_up = (pad $u.magnitude $u.unit)
        let text = $"↓ ($label_down)\n↑ ($label_up)"
        {text: $text, tooltip: $tip, class: "netspeed"} | to json -r | print
    }
}
