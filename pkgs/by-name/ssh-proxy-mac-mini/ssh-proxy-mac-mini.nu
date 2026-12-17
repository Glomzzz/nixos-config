# ssh-proxy-mac-mini PORT HOST: the ssh ProxyCommand for the Mac mini. It connects over the LAN when the
# Mac mini answers there (mDNS first, then the known address), and over Tailscale otherwise.

# The first IPv4 address in getent output outside the Tailscale 100. range (the awk filter).
def first-public-ipv4 [output: string]: nothing -> string {
    $output
    | lines
    | each {|line| $line | str trim | split row -r '\s+' | first }
    | where {|addr| ($addr != "") and (not ($addr | str starts-with "100.")) }
    | get -o 0
    | default ""
}

# An mDNS name that nobody answers takes getent about 15 s to give up, so the lookup is capped at 2 s.
def resolve-lan-ip [name: string]: nothing -> string {
    first-public-ipv4 (^timeout 2 getent ahostsv4 $name | complete | get stdout)
}

# A candidate is used when the kernel routes it directly on the LAN and it accepts the port.
def usable-lan-ip [candidate: string, port: string]: nothing -> bool {
    if $candidate == "" { return false }
    let route = (^ip -4 route get $candidate | complete | get stdout | str trim)
    if ($route == "") or ($route =~ '(^| )via | dev tailscale0( |$)') { return false }
    (^nc -n -z -w 3 $candidate $port | complete | get exit_code) == 0
}

def main [port: string, host: string] {
    let lan_host = "mac-mini.local"
    let lan_ip_fallback = "192.168.1.4"
    mut target = ""
    for candidate in [(resolve-lan-ip $lan_host) $lan_ip_fallback] {
        if (usable-lan-ip $candidate $port) {
            $target = $candidate
            break
        }
    }
    if $target == "" {
        $target = (^tailscale ip -4 $host | str trim)
    }
    ^nc -n $target $port
}
