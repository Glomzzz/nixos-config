# Publishing services on the tailnet

`services.tailnet-serve` publishes local services on a host's own tailnet name (for example
`geekpro.<tailnet>.ts.net`) through the `tailscaled` the host already runs. It drives the node-level
`tailscale serve` configuration, so it adds no tailnet device. It exists on every NixOS host and on the Mac mini;
phones have no `tailscaled` and are not covered.

Concord's `mesh.tailscale` is not an option for this: it can only dial out and does not accept inbound tailnet
connections (docs/concord.md).

## Declaring entries

```nix
services.tailnet-serve.entries = {
  dashboard = {
    port = 443;                          # the tailnet-side port
    target = "http://127.0.0.1:9091";    # what it forwards to
  };
  ssh-alt = {
    kind = "tcp";                        # https (default), http, tcp or tls-terminated-tcp
    port = 2222;
    target = "tcp://127.0.0.1:22";
  };
};
```

An entry is identified by its kind and port; two entries with the same kind and port are refused at evaluation.
`target` is whatever `tailscale serve` accepts: a local port, `localhost:3000`, or a URL.

## Declared and hand-made entries live together

Only the entries declared here are managed. The apply step (`modules/shared/tailnet-serve/apply.nu`) remembers
their kinds and ports in `/var/lib/tailnet-serve/managed.json`.

| Situation | What the apply does |
|---|---|
| An entry was added by hand with `tailscale serve` | Left alone. |
| A declared entry is new | Set with `tailscale serve --bg --<kind>=<port> <target>`. |
| A declared entry was removed from the set | Turned off, if it is still there. One already removed by hand is skipped. |
| A declared kind and port was set by hand | The declaration replaces it; the apply prints which one. |
| An apply fails for one entry | The others are still applied, the failed one that was managed stays remembered, and the unit fails (a NixOS unit retries every 30 seconds, five times in ten minutes; the launchd job retries every 30 seconds). |

`services.tailnet-serve.rebuildAll = true` changes this: every apply starts with `tailscale serve reset`, so only
the declared entries exist afterwards and nothing set by hand survives.

`tailscale serve status` shows the result, managed or not.

## Temporary entries

Use the CLI directly, for example `sudo tailscale serve --bg --http=8080 http://127.0.0.1:3000` or `--tcp=2222 tcp://127.0.0.1:22`, check with `tailscale serve status`, and remove with `sudo tailscale serve --yes --http=8080 off`. `sudo` is needed until the host has switched to a configuration that sets the operator.

The service itself listens on `127.0.0.1` and `tailscaled` forwards to it. Who may connect is decided by the tailnet ACL, which is not in this repository. Changing a live host's serve configuration needs the user's approval: remove any temporary entry you added and leave `tailscale serve status` as you found it. Never use `tailscale funnel` (public internet), and never expose the proxy core's controller (9090) or dashboard.

## Operator

`services.tailnet-serve.operator` (default: the host's user) is set as the tailscale operator, so `tailscale serve`
and the other commands run without `sudo`. NixOS passes it as `services.tailscale.extraSetFlags`; on the Mac the
launchd job runs `tailscale set --operator`. Set it to `null` to leave the operator alone.

## How it runs

- NixOS (`modules/nixos/services/tailnet-serve.nix`): the oneshot unit `tailnet-serve.service`, after
  `tailscaled.service`, at boot and on every switch that changes the entries. Logs: `journalctl -u tailnet-serve`.
- Mac mini (`modules/darwin/tailnet-serve.nix`): the launchd job `org.nixos.tailnet-serve`. Log:
  `/var/log/tailnet-serve.log`.

Both wait up to two minutes for `tailscaled` to report a running, logged-in node before applying.

## Before using HTTPS entries

`https` entries need MagicDNS and HTTPS certificates enabled for the tailnet in the admin console. `http`, `tcp`
and `tls-terminated-tcp` entries do not need the certificates.

## Not covered

Tailscale Services (`svc:name`, with their own names and virtual addresses) are a separate layer, configured with
`tailscale serve set-config`. NixOS has `services.tailscale.serve` for it; it applies the whole Services
configuration at once, so use it or hand-made services on a host, not both.
