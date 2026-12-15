# Antigravity CLI through the loopback listener on 127.0.0.1:20174 (mihomo base.nix), which routes through the
# ai group to vless-sg, with vless-sg-direct as the direct SG fallback. Only this command gets the proxy variables.
def --wrapped agy [...rest] {
    let proxy = "http://127.0.0.1:20174"
    with-env {HTTPS_PROXY: $proxy, HTTP_PROXY: $proxy} { ^agy ...$rest }
}
