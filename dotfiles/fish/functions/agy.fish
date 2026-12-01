# Antigravity CLI through the loopback listener on 127.0.0.1:20174 (mihomo base.nix),
# which routes to vless-sg via vless-hk. Only this command gets the proxy variables.
function agy --wraps agy --description 'Antigravity CLI through the mihomo Singapore listener'
    set --local --export HTTPS_PROXY http://127.0.0.1:20174
    set --local --export HTTP_PROXY http://127.0.0.1:20174
    command agy $argv
end
