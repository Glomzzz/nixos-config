#!/usr/bin/env -S nu --no-config-file
# Serve chosen fields of a secrets file (default secrets/shared/nodes.yaml) once, over the tailnet.
# Usage: serve-secret-once FIELD... [--ttl SECONDS] [--file PATH]
#   e.g. serve-secret-once wireguard.hk.host wireguard.hk.private_key
# Prints a single-use URL. One GET returns JSON [{key, value}, ...]; then the
# server exits. It also exits when the TTL ends without a fetch.
# Plaintext stays in memory: secrets reach python over stdin only (never argv or files).
# Prints the URL and status lines, never field values.

const server_py = r#'
import json, sys, time
from http.server import BaseHTTPRequestHandler, HTTPServer

ip, port, ttl = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
cfg = json.load(sys.stdin)
path = "/" + cfg["token"]
body = json.dumps(cfg["payload"]).encode()
state = {"served": False}


class Handler(BaseHTTPRequestHandler):
    timeout = 10  # drop stalled clients so they cannot hold the single slot

    def do_GET(self):
        if self.path != path or state["served"]:
            self.send_error(404)
            return
        state["served"] = True  # consume before sending: the token is single-use even if the send fails
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, fmt, *args):
        pass  # request lines contain the token; never log them


srv = HTTPServer((ip, port), Handler)
srv.timeout = 1
deadline = time.monotonic() + ttl
while not state["served"] and time.monotonic() < deadline:
    srv.handle_request()
srv.server_close()
print("served" if state["served"] else "expired without a fetch", file=sys.stderr)
sys.exit(0 if state["served"] else 1)
'#

# Returns the string at a dotted path such as wireguard.hk.host; errors if missing or not a string.
def lookup-field [data: record, dotted: string] {
    let value = ($dotted | split row "." | reduce --fold $data {|part, node|
        if ($node | describe | str starts-with "record") { $node | get -o $part } else { null }
    })
    if ($value | describe) != "string" {
        error make {msg: $"($dotted) is not a string field in the secrets file"}
    }
    $value
}

def main [
    ...fields: string # secret field paths, for example wireguard.hk.host
    --ttl: int = 300 # seconds before an unclaimed URL expires
    --file: string # secrets file, for example secrets/hosts/geekpro.yaml; default ~/nixos-secrets/secrets/shared/nodes.yaml
] {
    if ($fields | is-empty) {
        error make {msg: "name at least one field, for example: wireguard.hk.host"}
    }
    if $ttl < 1 {
        error make {msg: "--ttl must be at least 1 second"}
    }
    let file = if $file == null {
        $"($env.HOME)/nixos-secrets/secrets/shared/nodes.yaml"
    } else {
        $file
    }
    if not ($file | path exists) {
        error make {msg: $"secrets file not found: ($file)"}
    }

    let ts = (^tailscale ip -4 | complete)
    if $ts.exit_code != 0 {
        error make {msg: "tailscale ip -4 failed; is tailscale up?"}
    }
    let ip = ($ts.stdout | lines | first | str trim)

    # One decrypt for the whole file; only the requested fields are kept.
    let dec = (^sops decrypt --output-type json $file | complete)
    if $dec.exit_code != 0 {
        error make {msg: $"sops could not decrypt ($file): ($dec.stderr | str trim)"}
    }
    let data = ($dec.stdout | from json)
    let payload = ($fields | each {|f| {key: $f, value: (lookup-field $data $f)} })

    let token = (random chars --length 43)
    let port = (random int 49152..65535)
    print $"http://($ip):($port)/($token)"
    print -e $"Single use; expires in ($ttl) seconds. Listening on ($ip):($port)."
    {token: $token, payload: $payload} | to json | ^python3 -c $server_py $ip ($port | into string) ($ttl | into string)
}
