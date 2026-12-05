# Antigravity CLI through the loopback listener on 127.0.0.1:20174 (mihomo base.nix), which routes to vless-sg
# via vless-hk. Only this command gets the proxy variables (the fish version, dotfiles/fish/functions/agy.fish).
def --wrapped agy [...rest] {
    let proxy = "http://127.0.0.1:20174"
    with-env {HTTPS_PROXY: $proxy, HTTP_PROXY: $proxy} { ^agy ...$rest }
}
