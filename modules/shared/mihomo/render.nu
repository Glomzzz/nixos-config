#!/usr/bin/env -S nu --no-config-file
# mihomo-render: renders mihomo's proxy and group configuration on top of a base file.
#
# Proxy sources:
# - vless-hk, vless-sg and vless-us: REALITY nodes from secrets (vless.<region>.*). They do not depend on the subscription.
#   vless-us dials through vless-hk, like vless-sg; vless-sg-direct is a same-exit backup for vless-sg without the relay.
#   General traffic uses the vless-pool group (both nodes; the faster one wins). The ai group (Anthropic, OpenAI,
#   Google/Gemini and the Antigravity listener) is a fallback group: vless-sg first, vless-sg-direct second.
#   Singapore nodes (vless-sg and subscription nodes named SG, Singapore or 新加坡)
#   dial through vless-hk as a mid-point hop.
# - warp: optional Cloudflare WARP node (MASQUE), from one device's registration (warp.<device>.* in secrets,
#   written by warp-register). It is only a manual choice in the proxy group. It dials Cloudflare through the
#   warp-upstream group: DIRECT first, vless-hk selectable in the dashboard. Without the --warp-* files there is
#   no warp node and no warp-upstream group.
# - subscription nodes: fetched from the private subscription URL (VLESS, Trojan, AnyTLS). They are the fallback
#   behind vless-pool, used only while both VLESS nodes fail.
#
# Secret values are passed as file paths, never as arguments, and only counts are printed. Error messages never
# contain the subscription URL, which is itself a secret. The rendered configuration is written with mode 0600.
#
# --no-subscription renders the phone profile instead: the VLESS nodes only, no subscription, cache or clash
# secret. The output name decides the format: a .yaml name is written as YAML, anything else as JSON.
#
# After each successful fetch the node list is encrypted to the YubiKey's public encryption subkey. When the
# subscription is unreachable, subscription nodes come from, in order: the last rendered configuration (this
# boot), then the cache unlocked by the unlock command. With neither, the proxy runs on the VLESS nodes alone.

# Names that subscription nodes must not take: our groups, our VLESS nodes, and mihomo's built-in names.
const RESERVED = ["proxy" "default" "vless-pool" "auto" "dns-auto" "ai" "skillw-api" "vless-hk" "vless-sg" "vless-sg-direct" "vless-us" "warp" "warp-upstream" "tailscale" "tailnet" "DIRECT" "direct" "REJECT" "reject" "GLOBAL" "global"]
const PROXY_TYPES = ["vless" "trojan" "anytls"]
# Fingerprints accepted by mihomo's client-fingerprint option.
const CLIENT_FINGERPRINTS = {chrome: "chrome", firefox: "firefox", safari: "safari", ios: "iOS", android: "android", edge: "edge", "360": "360", qq: "qq", random: "random"}
const REALITY_FINGERPRINT = "chrome"
# Sent with the subscription request. Not yet tested against the provider with another value.
const USER_AGENT = "v2rayA"
const TEST_URL = "https://cp.cloudflare.com/generate_204"
# Subscription info entries are not servers ("剩余 13.21GB 流量", "将在 11-12 恢复", ...).
const INFO_NODE = '剩余|将在|订阅更新'
# Automatic selection tests only these exit regions; the manual selector keeps all.
const AUTO_REGION = '(?i)\b(HK|TW|JP|SG|KR|US|UK|AU|MY|PH|VN)\b|Hong Kong|Taiwan|Japan|California|新加坡|香港|台湾|日本|韩国|美国|英国|澳大利亚|马来西亚|菲律宾|越南'
# Turkey exits, and nodes the subscription marks as failing, stay manual-only.
const AUTO_EXCLUDE = '土耳其|故障'
# vless-sg, vless-us and subscription SG nodes dial through vless-hk (dialer-proxy); vless-sg-direct stays direct. Singapore is slow direct; vless-us is relayed by choice.
const SG_REGION = '(?i)\bSG\b|Singapore|新加坡'
const RELAY = "vless-hk"
const UUID_RE = '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
const HOST_RE = '^[A-Za-z0-9._:-]+$'
# A bare hostname: no port, no path, no whitespace.
const SNI_RE = '^[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?(?:\.[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?)*$'
const HEX_RE = '^[0-9a-fA-F]*$'
const IPV4_RE = '^(?:[0-9]{1,3}\.){3}[0-9]{1,3}(?:/32)?$'
const IPV6_RE = '^[0-9a-fA-F:]+(?:/128)?$'
# WARP's MASQUE endpoint: HTTP/3 on UDP 443, with WARP's usual 1280-byte inner MTU.
const WARP_PORT = 443
const WARP_MTU = 1280

# n "=" signs: base64 padding.
def equals [n: int]: nothing -> string {
    if $n <= 0 { "" } else { 1..$n | each {|_| "=" } | str join }
}

# describe reports a list of records as "table", so both names count as lists.
def is-list [value: any]: nothing -> bool {
    let kind = ($value | describe)
    ($kind | str starts-with "list") or ($kind | str starts-with "table")
}

def fail [message: string] {
    error make {msg: $message}
}

def unsupported [] {
    error make {msg: "unsupported link"}
}

# The value of a secret file: trimmed, non-empty, a single line.
def read-value [path: string]: nothing -> string {
    let value = (open --raw $path | str trim)
    if ($value == "") or ($value | str contains "\r") or ($value | str contains "\n") or ($value | str contains (char nul)) {
        fail $"invalid value in ($path | path basename)"
    }
    $value
}

# The controller API secret: generated once, kept in a 0600 file in the state directory.
def read-or-create-secret [path: string]: nothing -> string {
    if not ($path | path exists) {
        # install creates the file with mode 0600 before any secret is written into it.
        ^install -m 600 /dev/null $path
        random chars --length 32 | save -f --raw $path
    }
    read-value $path
}

def fetch-text [url: string, timeout: duration]: nothing -> string {
    let body = (http get --raw --max-time $timeout --headers {User-Agent: $USER_AGENT} $url)
    if ($body | describe) == "binary" { $body | decode utf-8 } else { $body }
}

# Share links from the subscription: plain text, or base64 (standard or URL-safe) of plain text.
def share-links [text: string]: nothing -> list<string> {
    let body = if ($text | str contains "://") {
        $text
    } else {
        let compact = ($text | str replace -a -r '\s' '')
        let padded = ($compact + (equals ((4 - (($compact | str length) mod 4)) mod 4)))
        try {
            $padded | decode base64 | decode utf-8
        } catch {
            $padded | decode base64 --url | decode utf-8
        }
    }
    $body | lines | each {|line| $line | str trim } | where {|line| $line | str contains "://" }
}

# host and port of a host:port string. IPv6 literals are bracketed. An empty port is null.
def parse-hostport [hostport: string]: nothing -> record {
    let bracketed = ($hostport | str starts-with "[")
    let host = (if $bracketed { $hostport | split row "]" | first | str replace "[" "" } else { $hostport | split row ":" | first })
    let after = (if $bracketed { $hostport | split row "]" | skip 1 | str join "]" } else { $hostport | split row ":" | skip 1 | str join ":" })
    let port_text = ($after | str replace -r '^:' '')
    let port = (if $port_text == "" {
        null
    } else {
        let value = ($port_text | into int)
        if ($value < 0) or ($value > 65535) { fail "port out of range" }
        $value
    })
    {host: ($host | str lowercase), port: $port}
}

# The parts of a link that the parsers use: username, host, port, raw query and raw fragment.
def url-parts [link: string]: nothing -> record {
    let rest = ($link | split row "://" | skip 1 | str join "://")
    let before_fragment = ($rest | split row "#" | first)
    let fragment = ($rest | split row "#" | skip 1 | str join "#")
    let before_query = ($before_fragment | split row "?" | first)
    let query = ($before_fragment | split row "?" | skip 1 | str join "?")
    let netloc = ($before_query | split row "/" | first)
    let at = ($netloc | split row "@")
    let userinfo = (if ($at | length) > 1 { $at | drop 1 | str join "@" } else { "" })
    let endpoint = (parse-hostport ($at | last))
    {
        username: ($userinfo | split row ":" | first),
        host: $endpoint.host,
        port: $endpoint.port,
        query: $query,
        fragment: $fragment,
    }
}

# Query parameters: the last value of a repeated name wins, and a name without a value is blank.
def query-of [query: string]: nothing -> record {
    mut out = {}
    for pair in ($query | split row "&") {
        if $pair == "" { continue }
        let parts = ($pair | str replace -a "+" " " | split row "=")
        let key = ($parts | first | url decode)
        let value = ($parts | skip 1 | str join "=" | url decode)
        $out = ($out | upsert $key $value)
    }
    $out
}

def qget [query: record, key: string, fallback: string]: nothing -> string {
    let value = ($query | get -o $key)
    if $value == null { $fallback } else { $value }
}

def need-endpoint [parts: record] {
    if ($parts.host == "") or ($parts.port == null) { unsupported }
}

def display-name [parts: record, scheme: string]: nothing -> string {
    let name = ($parts.fragment | url decode | str trim)
    if $name == "" { $"($scheme)-($parts.host):($parts.port)" } else { $name }
}

def fingerprint-of [query: record]: nothing -> string {
    let raw = (qget $query "fp" "")
    let key = (if $raw == "" { "chrome" } else { $raw | str lowercase })
    $CLIENT_FINGERPRINTS | get -o $key | default "chrome"
}

def parse-vless [link: string]: nothing -> record {
    let parts = (url-parts $link)
    let query = (query-of $parts.query)
    need-endpoint $parts
    if ((qget $query "type" "tcp") not-in ["" "tcp"]) or ((qget $query "headerType" "none") not-in ["" "none"]) { unsupported }
    let uuid = ($parts.username | url decode)
    if not ($uuid =~ $UUID_RE) { unsupported }
    let name = (display-name $parts "vless")
    let sni = (qget $query "sni" "")
    mut proxy = {
        name: $name,
        type: "vless",
        server: $parts.host,
        port: $parts.port,
        uuid: $uuid,
        network: "tcp",
        tls: true,
        udp: true,
        servername: (if $sni == "" { $parts.host } else { $sni }),
        "client-fingerprint": (fingerprint-of $query),
    }
    let security = (qget $query "security" "")
    if $security == "reality" {
        let public_key = (qget $query "pbk" "")
        if $public_key == "" { unsupported }
        mut reality = {"public-key": $public_key, "short-id": (qget $query "sid" "")}
        # Share links from servers that require X25519MLKEM768 carry this hint.
        if (qget $query "support-x25519mlkem768" "") in ["1" "true"] {
            $reality = ($reality | upsert "support-x25519mlkem768" true)
        }
        $proxy = ($proxy | upsert "reality-opts" $reality)
    } else if $security != "tls" {
        unsupported
    }
    let flow = (qget $query "flow" "")
    if $flow != "" { $proxy = ($proxy | upsert flow $flow) }
    {proxy: $proxy, name: $name}
}

def parse-trojan [link: string]: nothing -> record {
    let parts = (url-parts $link)
    let query = (query-of $parts.query)
    need-endpoint $parts
    let password = ($parts.username | url decode)
    if $password == "" { unsupported }
    let name = (display-name $parts "trojan")
    let sni = (qget $query "sni" "")
    mut proxy = {
        name: $name,
        type: "trojan",
        server: $parts.host,
        port: $parts.port,
        password: $password,
        sni: (if $sni == "" { $parts.host } else { $sni }),
        "skip-cert-verify": ((qget $query "allowInsecure" "0") in ["1" "true"]),
        udp: true,
    }
    let kind = (qget $query "type" "tcp")
    if $kind == "grpc" {
        let grpc = {"grpc-service-name": (qget $query "serviceName" "")}
        $proxy = ($proxy | upsert network "grpc" | upsert "grpc-opts" $grpc)
    } else if $kind not-in ["" "tcp"] {
        unsupported
    }
    {proxy: $proxy, name: $name}
}

def parse-anytls [link: string]: nothing -> record {
    let parts = (url-parts $link)
    let query = (query-of $parts.query)
    need-endpoint $parts
    let password = ($parts.username | url decode)
    if ($password == "") or ((qget $query "type" "tcp") not-in ["" "tcp"]) { unsupported }
    let name = (display-name $parts "anytls")
    let insecure = (if ("insecure" in ($query | columns)) { $query.insecure } else { qget $query "allowInsecure" "0" })
    let sni = (qget $query "sni" "")
    {
        proxy: {
            name: $name,
            type: "anytls",
            server: $parts.host,
            port: $parts.port,
            password: $password,
            sni: (if $sni == "" { $parts.host } else { $sni }),
            "skip-cert-verify": ($insecure in ["1" "true"]),
            udp: true,
        },
        name: $name,
    }
}

# A link's parsed proxy, or ok: false when the link is unsupported or malformed.
def parse-link [link: string]: nothing -> record {
    let scheme = ($link | split row "://" | first | str lowercase)
    try {
        let parsed = (match $scheme {
            "vless" => { parse-vless $link }
            "trojan" | "trojan-go" => { parse-trojan $link }
            "anytls" => { parse-anytls $link }
            _ => { unsupported }
        })
        {ok: true, proxy: $parsed.proxy, name: $parsed.name}
    } catch {
        {ok: false, proxy: {}, name: ""}
    }
}

def build-nodes [links: list<string>]: nothing -> record {
    mut nodes = []
    mut skipped = 0
    mut used = $RESERVED
    for link in $links {
        let parsed = (parse-link $link)
        if not $parsed.ok {
            $skipped = $skipped + 1
            continue
        }
        mut unique = $parsed.name
        mut index = 2
        while $unique in $used {
            $unique = $"($parsed.name) \(($index)\)"
            $index = $index + 1
        }
        $used = ($used | append $unique)
        $nodes = ($nodes | append ($parsed.proxy | upsert name $unique))
    }
    if ($nodes | is-empty) { fail "subscription has no supported nodes" }
    {nodes: $nodes, skipped: $skipped}
}

def drop-info-entries [nodes: list]: nothing -> list {
    let kept = ($nodes | where {|node| not ($node.name =~ $INFO_NODE) })
    if ($kept | is-empty) { fail "no servers left after dropping subscription info entries" }
    $kept
}

# The REALITY node built from the secret fields. Errors name the field, never its value.
def vless-proxy [values: record, name: string]: nothing -> record {
    if not ($values.host =~ $HOST_RE) { fail $"($name) host is malformed" }
    let port = (try { $values.port | into int } catch { fail $"($name) port is not a number" })
    if ($port < 1) or ($port > 65535) { fail $"($name) port is out of range" }
    if not ($values.uuid =~ $UUID_RE) { fail $"($name) uuid is malformed" }
    let public_key = ($values | get "public-key")
    let pad = ((4 - (($public_key | str length) mod 4)) mod 4)
    let raw = (try { ($public_key + (equals $pad)) | decode base64 --url } catch { fail $"($name) public key is not base64" })
    if ($raw | bytes length) != 32 { fail $"($name) public key must decode to 32 bytes" }
    let short_id = ($values | get "short-id")
    if ((($short_id | str length) mod 2) != 0) or (($short_id | str length) > 16) or (not ($short_id =~ $HEX_RE)) {
        fail $"($name) short id must be hex, even length, at most 16"
    }
    let sni = ($values | get sni)
    if not ($sni =~ $SNI_RE) { fail $"($name) sni must be a bare hostname \(no port, no path\)" }
    {
        name: $name,
        type: "vless",
        server: $values.host,
        port: $port,
        uuid: $values.uuid,
        network: "tcp",
        tls: true,
        udp: true,
        flow: "xtls-rprx-vision",
        servername: $sni,
        "client-fingerprint": $REALITY_FINGERPRINT,
        "reality-opts": {"public-key": $public_key, "short-id": $short_id, "support-x25519mlkem768": true},
    }
}

# The WARP node (MASQUE). Both keys are standard base64 of DER: the device's EC private key and Cloudflare's
# endpoint public key. Errors name the field, never its value.
def warp-proxy [values: record]: nothing -> record {
    for field in ["private-key" "public-key"] {
        let raw = (try { $values | get $field | decode base64 } catch { fail $"warp ($field) is not base64" })
        if (($raw | bytes length) < 32) or (($raw | bytes at 0..0) != 0x[30]) { fail $"warp ($field) is not a DER key" }
    }
    if not ($values.server =~ $HOST_RE) { fail "warp server is malformed" }
    if not ($values.ipv4 =~ $IPV4_RE) { fail "warp ipv4 is malformed" }
    if not ($values.ipv6 =~ $IPV6_RE) { fail "warp ipv6 is malformed" }
    {
        name: "warp",
        type: "masque",
        server: $values.server,
        port: $WARP_PORT,
        "private-key": ($values | get "private-key"),
        "public-key": ($values | get "public-key"),
        ip: $values.ipv4,
        ipv6: $values.ipv6,
        mtu: $WARP_MTU,
        udp: true,
        "dialer-proxy": "warp-upstream",
    }
}

# Subscription-style proxies with unique, non-reserved names. Other entries are ignored.
def usable-proxies [candidates: list]: nothing -> list {
    mut kept = []
    mut used = $RESERVED
    for proxy in $candidates {
        if not (($proxy | describe) | str starts-with "record") { continue }
        if not ((($proxy | get -o type)) in $PROXY_TYPES) { continue }
        let name = ($proxy | get -o name)
        if ((($name | describe)) != "string") or ($name == "") or ($name in $used) { continue }
        $used = ($used | append $name)
        $kept = ($kept | append $proxy)
    }
    $kept
}

def read-nodes-file [path: string]: nothing -> list {
    try {
        let data = (open --raw $path | from json)
        if (is-list $data) { usable-proxies $data } else { [] }
    } catch {
        []
    }
}

# Only subscription proxies from the last rendered configuration; VLESS nodes and groups come from the inputs.
def previous-nodes [path: string]: nothing -> list {
    try {
        let previous = (open --raw $path | from json)
        let proxies = ($previous | get -o proxies)
        if (($previous | describe) | str starts-with "record") and (is-list $proxies) {
            usable-proxies $proxies
        } else {
            []
        }
    } catch {
        []
    }
}

# Fetches and parses the subscription. The error text is never reported, because it can contain the URL.
def fetch-nodes [url: string, timeout: duration]: nothing -> record {
    try {
        let found = (build-nodes (share-links (fetch-text $url $timeout)))
        let kept = (drop-info-entries $found.nodes)
        {ok: true, nodes: $kept, skipped: $found.skipped}
    } catch {
        {ok: false, nodes: [], skipped: 0}
    }
}

# The private routes reached through warp (base.nix x-warp-routes): a DNS policy per domain through Gateway inside
# the tunnel, and DOMAIN-SUFFIX and IP-CIDR rules to warp right after the tailnet DIRECT rules. The key is
# removed in every case; without a warp node nothing is added, so no rule names a missing proxy.
def warp-routes [base: record, warp: any]: nothing -> record {
    let routes = ($base | get -o "x-warp-routes")
    let base = ($base | reject -o "x-warp-routes")
    if ($warp == null) or ($routes == null) { return $base }
    let servers = ($routes.nameservers | each {|server| $"($server)#warp" })
    let dns = ($base | get -o dns | default {})
    let policy = ($routes.domains | reduce -f ($dns | get -o "nameserver-policy" | default {}) {|domain, acc| $acc | upsert $"+.($domain)" $servers })
    let added = (($routes.domains | each {|domain| $"DOMAIN-SUFFIX,($domain),warp" }) ++ ($routes.cidrs | each {|cidr| $"IP-CIDR,($cidr),warp,no-resolve" }))
    let rules = ($base | get -o rules | default [])
    let tailnet = ($rules | enumerate | where {|rule| $rule.item =~ '^IP-CIDR6?,(100\.64\.0\.0/10|fd7a:115c:a1e0::/48),DIRECT' } | get index)
    if ($tailnet | is-empty) { fail "base rules have no tailnet DIRECT rule to place the warp routes after" }
    let at = (($tailnet | math max) + 1)
    $base | upsert dns ($dns | upsert "nameserver-policy" $policy) | upsert rules (($rules | take $at) ++ $added ++ ($rules | skip $at))
}

# The phone has no system tailscaled, so mihomo's tailscale outbound (tsnet) carries the tailnet. base-android.nix
# marks the profile with x-tailnet; this builds the node from that mark. The name is fixed: mihomo registers proxies
# and groups in one map, so a user-chosen name could collide with DIRECT or a group, and a name holding "/" would
# desync the DNS transport lookup from the node. Without an auth key file the node logs in with an interactive URL,
# which is the preferred route: no key ends up in the profile. The key file exists for when the client's log does not
# show that URL; like every other secret here it arrives as a 0600 file, never as an argument.
def tailnet-node [spec: record, hostname: string, auth_key_file: string]: nothing -> record {
    let auth_key = (if $auth_key_file == "" { "" } else { read-value $auth_key_file })
    {name: "tailscale", type: "tailscale"}
    | merge ($spec | get -o proxy | default {})
    | merge (if $hostname == "" { {} } else { {hostname: $hostname} })
    | merge (if $auth_key == "" { {} } else { {"auth-key": $auth_key} })
}

# The tailnet ranges and names go to the tailscale node instead of DIRECT, and the tailnet's own names resolve through
# it (MagicDNS) rather than the system resolver, which knows nothing about the tailnet on the phone. The key is removed
# in every case; without it the profile is unchanged. warp-routes runs first: it places the private warp routes after
# the tailnet DIRECT rules, so those rules still say DIRECT when it looks for them.
def tailnet-range? [rule: string]: nothing -> bool {
    $rule =~ '^IP-CIDR6?,(100\.64\.0\.0/10|fd7a:115c:a1e0::/48)(,|$)'
}

def tailnet-name? [rule: string, domains: list]: nothing -> bool {
    let parts = ($rule | split row ',')
    (($parts | length) >= 2) and ($parts.0 == "DOMAIN-SUFFIX") and ($parts.1 in $domains)
}

# A bare tailnet host name. The tailnet ranges carry no-resolve, so a name alone never matches them: it needs a rule
# that names it, which is also why the host needs its own resolver entry below.
def tailnet-host? [rule: string, hosts: list]: nothing -> bool {
    let parts = ($rule | split row ',')
    (($parts | length) >= 2) and ($parts.0 == "DOMAIN") and ($parts.1 in $hosts)
}

def tailnet-routes [base: record, core: string]: nothing -> record {
    let spec = ($base | get -o "x-tailnet")
    let base = ($base | reject -o "x-tailnet")
    if $spec == null { return $base }
    let group = ($spec | get -o group | default "tailnet")
    let domains = ($spec | get -o domains | default ["ts.net"])
    let hosts = ($spec | get -o hosts | default [])
    let rules = ($base | get -o rules | default [])
    # base.nix keeps the ts.net rule with the local names, well below the tailnet ranges. The names are rebuilt inside
    # the tailnet block instead: first match wins, so a second, dead DIRECT rule further down would only mislead.
    let kept = ($rules | where {|rule| not (tailnet-name? $rule $domains) and not (tailnet-host? $rule $hosts) })
    let indexes = ($kept | enumerate | where {|rule| tailnet-range? $rule.item } | get index)
    if ($indexes | is-empty) { fail "x-tailnet: the rules have no tailnet range to redirect" }
    let ranges = ($kept | each {|rule| if (tailnet-range? $rule) { $rule | str replace ",DIRECT" $",($group)" } else { $rule } })
    let at = (($indexes | math max) + 1)
    let named = (($domains | each {|domain| $"DOMAIN-SUFFIX,($domain),($group)" }) ++ ($hosts | each {|host| $"DOMAIN,($host),($group)" }))
    let routed = ($base | upsert rules (($ranges | take $at) ++ $named ++ ($ranges | skip $at)))
    # Concord answers MagicDNS names and split-DNS suffixes itself once mesh.tailscale is on, and skips ts:// servers.
    if $core == "concord" { return $routed }
    let dns = ($base | get -o dns | default {})
    let suffix_policy = ($domains | reduce -f ($dns | get -o "nameserver-policy" | default {}) {|domain, acc| $acc | upsert $"+.($domain)" ["ts://tailscale"] })
    let policy = ($hosts | reduce -f $suffix_policy {|host, acc| $acc | upsert $host ["ts://tailscale"] })
    $routed | upsert dns ($dns | upsert "nameserver-policy" $policy)
}

# Concord joins a tailnet as a device-level mesh, not as a proxy node, and reserves the outbound name TAILSCALE for it.
# The spec's proxy keys (ip-version, udp) belong to mihomo's node and have no counterpart here. As with the mihomo node,
# no auth key means an interactive login URL.
def tailnet-mesh [hostname: string, auth_key_file: string]: nothing -> record {
    let auth_key = (if $auth_key_file == "" { "" } else { read-value $auth_key_file })
    {enable: true}
    | merge (if $hostname == "" { {} } else { {hostname: $hostname} })
    | merge (if $auth_key == "" { {} } else { {"auth-key": $auth_key} })
}

# What Concord does not read or does differently, removed so that its check stays free of warnings and so that nothing
# in the profile promises behaviour the core does not have: it never serves external-ui (the dashboard is a separate
# static server, whose origin joins the controller's CORS list), has one TUN stack of its own, adds the IPv6 TUN address
# itself when ipv6 is on and the host has IPv6, and only runs auto-redirect through nftables when it is asked for.
def concord-profile [config: record, tailnet: any, hostname: string, auth_key_file: string, dashboard_port: int]: nothing -> record {
    let tun = ($config | get -o tun)
    let config = ($config | reject -o "external-ui")
    let config = (if $tun == null { $config } else {
        let kept = ($tun | reject -o stack "inet6-address")
        $config | upsert tun (if ($tun | get -o "auto-redirect") == true { $kept } else { $kept | reject -o "auto-redirect" })
    })
    let cors = ($config | get -o "external-controller-cors")
    let config = (if ($cors == null) or ($dashboard_port == 0) { $config } else {
        let origins = ($cors | get -o "allow-origins" | default [])
        $config | upsert "external-controller-cors" ($cors | upsert "allow-origins" ($origins ++ [$"http://127.0.0.1:($dashboard_port)" $"http://localhost:($dashboard_port)"]))
    })
    if $tailnet == null { $config } else { $config | upsert mesh {tailscale: (tailnet-mesh $hostname $auth_key_file)} }
}

def render-config [base: record, nodes: list, vless: record, warp: any, clash_secret: string, tailnet_hostname: string, tailnet_auth_key_file: string, core: string, dashboard_port: int]: nothing -> record {
    let base = (warp-routes $base $warp)
    let tailnet = ($base | get -o "x-tailnet")
    let base = (tailnet-routes $base $core)
    let names = ($nodes | each {|node| $node.name })
    let auto_candidates = ($names | where {|name| ($name =~ $AUTO_REGION) and not ($name =~ $AUTO_EXCLUDE) })
    let auto_names = (if ($auto_candidates | is-empty) { $names } else { $auto_candidates })
    let vless_hk = ($vless | get "vless-hk")
    let vless_sg = ($vless | get "vless-sg")
    let vless_sg_direct = ($vless_sg | upsert name "vless-sg-direct")
    let vless_us = ($vless | get "vless-us")
    let proxies = (
        ([$vless_hk $vless_sg $vless_sg_direct $vless_us] ++ $nodes)
        | each {|proxy|
            if ($proxy.name != "vless-sg-direct") and (($proxy.name == "vless-sg") or ($proxy.name == "vless-us") or ($proxy.name =~ $SG_REGION)) {
                $proxy | upsert "dialer-proxy" $RELAY
            } else {
                $proxy
            }
        }
        | append (if ($tailnet == null) or ($core == "concord") { [] } else { [(tailnet-node $tailnet $tailnet_hostname $tailnet_auth_key_file)] })
        | append (if $warp == null { [] } else { [$warp] })
    )
    let warp_choice = (if $warp == null { [] } else { ["warp"] })
    # The subscription pool exists only with subscription nodes. An empty group fails mihomo -t, and a failed
    # test stops mihomo, which leaves the kill switch blocking egress.
    let pool = (["vless-pool"] ++ (if ($nodes | is-empty) { [] } else { ["auto"] }))
    mut groups = [
        # No DIRECT here: a manual pick must never send general traffic out of the real address.
        {name: "proxy", "type": "select", proxies: (["default"] ++ $pool ++ $names ++ ["vless-hk" "vless-sg" "vless-us"] ++ $warp_choice)},
        # General traffic: VLESS nodes first, the subscription pool only while both fail.
        {name: "default", "type": "fallback", proxies: $pool, url: $TEST_URL, interval: 60},
        # Both VLESS nodes; the faster one is used. vless-sg dials through vless-hk.
        {name: "vless-pool", "type": "url-test", proxies: ["vless-hk" "vless-sg"], url: $TEST_URL, interval: 120, tolerance: 50, lazy: true},
    ]
    if not ($nodes | is-empty) {
        # Automatic choice tests only the allowed regions. Re-tests every 120s.
        $groups = ($groups | append {name: "auto", "type": "url-test", proxies: $auto_names, url: $TEST_URL, interval: 120, tolerance: 50, lazy: true})
    }
    $groups = ($groups ++ [
        # DNS follows the same order as traffic: VLESS first, the subscription pool as fallback.
        {name: "dns-auto", "type": "fallback", proxies: $pool, url: $TEST_URL, interval: 60},
        # Anthropic, OpenAI, Google/Gemini and the Antigravity listener: vless-sg through
        # vless-hk first, then the direct SG backup while the HK path or vless-sg is unhealthy.
        {name: "ai", "type": "fallback", proxies: ["vless-sg" "vless-sg-direct"], url: $TEST_URL, interval: 60},
    ])
    # The Skillw API relays (skillw.com rules): fixed order, first healthy wins. DIRECT first, then
    # vless-hk, vless-sg and the subscription pool when subscription nodes exist, so the proxies
    # take over whenever the direct path fails its health check. Direct was once dropped from the
    # group: from this network the Cloudflare-proxied name times out direct (and so does the DoH
    # resolver 1.1.1.1, which took the domain's DNS down with it until the health check failed).
    $groups = ($groups | append {
        name: "skillw-api", "type": "fallback",
        proxies: (["DIRECT" "vless-hk" "vless-sg"] ++ (if ($nodes | is-empty) { [] } else { ["auto"] })),
        url: $TEST_URL, interval: 60
    })
    if $warp != null {
        # How warp reaches Cloudflare. DIRECT first: through vless-hk (VLESS XUDP) the MASQUE QUIC connection is
        # torn down by "quic: transport closed: short buffer" every few seconds (MetaCubeX/mihomo#3574), so TCP
        # through warp never connects. vless-hk stays selectable for when that is fixed. Either way the exit
        # address is Cloudflare's.
        $groups = ($groups | append {name: "warp-upstream", "type": "select", proxies: ["DIRECT" "vless-hk"]})
    }
    if $tailnet != null {
        # Only the tailnet ranges and ts.net names point here, and DIRECT stays selectable for the home LAN. The
        # node is not in the proxy group: without an exit node it cannot carry general traffic at all.
        $groups = ($groups | append {name: ($tailnet | get -o group | default "tailnet"), "type": "select", proxies: [(if $core == "concord" { "TAILSCALE" } else { "tailscale" }) "DIRECT"]})
    }
    # The phone profile has no clash secret: the controller belongs to the client app.
    let with_secret = (if $clash_secret == "" { $base } else { $base | upsert secret $clash_secret })
    let rendered = ($with_secret | upsert proxies $proxies | upsert "proxy-groups" $groups)
    if $core == "concord" { concord-profile $rendered $tailnet $tailnet_hostname $tailnet_auth_key_file $dashboard_port } else { $rendered }
}

def write-atomic [path: string, config: record]: nothing -> nothing {
    let dir = ($path | path dirname)
    let tmp = (^mktemp $"($dir)/.mihomo.XXXXXXXX" | str trim)
    try {
        let text = (if ($path | str ends-with ".yaml") { $config | to yaml } else { $config | to json -r })
        $text | save -f --raw $tmp
        ^chmod 600 $tmp
        ^mv -f $tmp $path
    } catch {|error|
        ^rm -f $tmp
        error make {msg: $error.msg}
    }
}

# Encrypts the node list to the YubiKey's public subkey, importing the keyring into a private homedir first.
def write-cache [opts: record, nodes: list]: nothing -> nothing {
    ^mkdir -p -m 700 $opts.gpg_home
    let imported = (^$opts.gpg --homedir $opts.gpg_home --batch --yes --import $opts.gpg_keyring | complete)
    if $imported.exit_code != 0 { fail "gpg import failed" }
    let dir = ($opts.cache_file | path dirname)
    let tmp = (^mktemp $"($dir)/.nodes.XXXXXXXX" | str trim)
    try {
        let encrypted = ($nodes | to json -r | ^$opts.gpg --homedir $opts.gpg_home --batch --yes --trust-model always --recipient $opts.gpg_recipient --encrypt --output $tmp | complete)
        if $encrypted.exit_code != 0 { fail "gpg encryption failed" }
        ^chmod 600 $tmp
        ^mv -f $tmp $opts.cache_file
    } catch {|error|
        ^rm -f $tmp
        error make {msg: $error.msg}
    }
}

def region-values [opts: record, region: string]: nothing -> record {
    {
        host: (read-value ($opts | get $"vless_($region)_host_file")),
        port: (read-value ($opts | get $"vless_($region)_port_file")),
        uuid: (read-value ($opts | get $"vless_($region)_uuid_file")),
        "public-key": (read-value ($opts | get $"vless_($region)_public_key_file")),
        "short-id": (read-value ($opts | get $"vless_($region)_short_id_file")),
        sni: (read-value ($opts | get $"vless_($region)_sni_file")),
    }
}

# The base file, the two REALITY nodes, the subscription URL and the controller secret.
def prepare-inputs [opts: record]: nothing -> record {
    let base = (open --raw $opts.base | from json)
    if ((($base | describe) | str starts-with "record") == false) or ("proxies" in ($base | columns)) or ("proxy-groups" in ($base | columns)) {
        fail "base must not define proxies or proxy-groups"
    }
    mut vless = {}
    for region in ["hk" "sg" "us"] {
        let name = $"vless-($region)"
        let node = (vless-proxy (region-values $opts $region) $name)
        $vless = ($vless | upsert $name $node)
    }
    let warp = (if $opts.warp == null { null } else {
        warp-proxy {
            "private-key": (read-value $opts.warp.private_key_file),
            "public-key": (read-value $opts.warp.public_key_file),
            server: (read-value $opts.warp.server_file),
            ipv4: (read-value $opts.warp.ipv4_file),
            ipv6: (read-value $opts.warp.ipv6_file),
        }
    })
    let url = (if $opts.no_subscription { "" } else { read-value $opts.subscription_file })
    let clash = (if $opts.no_subscription { "" } else { read-or-create-secret $opts.clash_secret_file })
    {base: $base, vless: $vless, warp: $warp, url: $url, clash: $clash}
}

def main [
    --base: string
    --subscription-file: string
    --vless-hk-host-file: string
    --vless-hk-port-file: string
    --vless-hk-uuid-file: string
    --vless-hk-public-key-file: string
    --vless-hk-short-id-file: string
    --vless-hk-sni-file: string
    --vless-sg-host-file: string
    --vless-sg-port-file: string
    --vless-sg-uuid-file: string
    --vless-sg-public-key-file: string
    --vless-sg-short-id-file: string
    --vless-sg-sni-file: string
    --vless-us-host-file: string
    --vless-us-port-file: string
    --vless-us-uuid-file: string
    --vless-us-public-key-file: string
    --vless-us-short-id-file: string
    --vless-us-sni-file: string
    --clash-secret-file: string
    --cache-file: string
    --unlocked-file: string
    --gpg: string
    --gpg-home: string
    --gpg-keyring: string
    --gpg-recipient: string
    --output: string
    --warp-private-key-file: string
    --warp-public-key-file: string
    --warp-server-file: string
    --warp-ipv4-file: string
    --warp-ipv6-file: string
    --no-subscription
    # The tailnet device name for the phone profile's tailscale node; empty leaves tsnet's default.
    --tailnet-hostname: string = ""
    # The tailscale auth key, as a file. Empty means the node logs in with an interactive URL instead.
    --tailscale-auth-key-file: string = ""
    # The proxy core the profile is for: mihomo, or concord (plans/concord-migration.md).
    --core: string = "mihomo"
    # Concord only: the loopback port of the static dashboard server, added to the controller's CORS origins. 0 adds none.
    --dashboard-port: int = 0
    --timeout: float = 30.0
] {
    if not ($core in ["mihomo" "concord"]) {
        print -e $"mihomo-render: --core must be mihomo or concord, got ($core)"
        exit 2
    }
    let opts = {
        base: $base,
        subscription_file: $subscription_file,
        vless_hk_host_file: $vless_hk_host_file,
        vless_hk_port_file: $vless_hk_port_file,
        vless_hk_uuid_file: $vless_hk_uuid_file,
        vless_hk_public_key_file: $vless_hk_public_key_file,
        vless_hk_short_id_file: $vless_hk_short_id_file,
        vless_hk_sni_file: $vless_hk_sni_file,
        vless_sg_host_file: $vless_sg_host_file,
        vless_sg_port_file: $vless_sg_port_file,
        vless_sg_uuid_file: $vless_sg_uuid_file,
        vless_sg_public_key_file: $vless_sg_public_key_file,
        vless_sg_short_id_file: $vless_sg_short_id_file,
        vless_sg_sni_file: $vless_sg_sni_file,
        vless_us_host_file: $vless_us_host_file,
        vless_us_port_file: $vless_us_port_file,
        vless_us_uuid_file: $vless_us_uuid_file,
        vless_us_public_key_file: $vless_us_public_key_file,
        vless_us_short_id_file: $vless_us_short_id_file,
        vless_us_sni_file: $vless_us_sni_file,
        clash_secret_file: $clash_secret_file,
        cache_file: $cache_file,
        unlocked_file: $unlocked_file,
        gpg: $gpg,
        gpg_home: $gpg_home,
        gpg_keyring: $gpg_keyring,
        gpg_recipient: $gpg_recipient,
        output: $output,
        no_subscription: $no_subscription,
    }
    # The phone profile needs no subscription, cache or clash secret; every other path is still required.
    let needed = (if $no_subscription {
        $opts | reject subscription_file clash_secret_file cache_file unlocked_file gpg gpg_home gpg_keyring gpg_recipient
    } else {
        $opts
    })
    if ($needed | values | any {|value| $value == null }) {
        print -e "mihomo-render: every path option is required"
        exit 2
    }
    # The WARP node is optional: all five --warp-* files, or none.
    let warp_files = {
        private_key_file: $warp_private_key_file,
        public_key_file: $warp_public_key_file,
        server_file: $warp_server_file,
        ipv4_file: $warp_ipv4_file,
        ipv6_file: $warp_ipv6_file,
    }
    let warp_given = ($warp_files | values | where {|value| $value != null } | length)
    if ($warp_given != 0) and ($warp_given != 5) {
        print -e "mihomo-render: give all five --warp-* files or none"
        exit 2
    }
    let opts = ($opts | insert warp (if $warp_given == 5 { $warp_files } else { null }))
    let inputs = (try { prepare-inputs $opts } catch {|error|
        print -e $"mihomo-render: ($error.msg)"
        exit 1
    })
    mut nodes = []
    mut skipped = 0
    if $opts.no_subscription {
        print -e "mihomo-render: phone profile, VLESS nodes only"
    } else {
        let fetched = (fetch-nodes $inputs.url ($timeout * 1sec))
        if $fetched.ok {
            $nodes = $fetched.nodes
            $skipped = $fetched.skipped
            try { write-cache $opts $nodes } catch { print -e "mihomo-render: cache not written" }
        } else {
            $nodes = (previous-nodes $opts.output)
            let source = (if ($nodes | is-empty) { "the YubiKey-unlocked cache" } else { "the last rendered configuration" })
            if ($nodes | is-empty) {
                $nodes = (read-nodes-file $opts.unlocked_file)
            }
            if ($nodes | is-empty) {
                print -e "mihomo-render: subscription unavailable and no cache; running on the VLESS nodes only"
            } else {
                print -e $"mihomo-render: subscription unavailable; reusing ($nodes | length) nodes from ($source)"
            }
        }
    }
    let config = (render-config $inputs.base $nodes $inputs.vless $inputs.warp $inputs.clash $tailnet_hostname $tailscale_auth_key_file $core $dashboard_port)
    write-atomic $opts.output $config
    print -e $"mihomo-render: ($nodes | length) subscription nodes, skipped ($skipped) unsupported; VLESS nodes: vless-hk, vless-sg, vless-sg-direct, vless-us(if $inputs.warp == null { '' } else { '; WARP node: warp' })"
}
