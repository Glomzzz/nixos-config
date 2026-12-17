# Concord as the proxy core

On the NixOS hosts and the Mac mini the proxy core is Concord by default; the iPad stays on mihomo. Concord (https://github.com/concord-net/concord, the core of FlClash) can replace
it on the NixOS hosts, the Mac mini and the Android phone. The iPad has no Concord build and stays on Clash Mi, which
runs mihomo. Nothing here is activated by a build: a switch changes the live network and needs your decision.

## Which core runs

- NixOS: `services.proxyCore = "mihomo" | "concord"` (modules/services/nixos/concord.nix). Only the chosen unit is
  wanted at boot; the units conflict because both bind 20170-20172, 20174, 9090 and the TUN device `mihomo0`.
- Mac mini: `services.macmini-concord` is on and `services.macmini-mihomo` off; to go back, swap them (hosts/darwin/macmini/concord.nix;
  an assertion refuses both).
- Phone: `mihomo-android --device redmi --core concord`, imported into FlClash. `--core concord --device ipad` is refused.

Both cores render the same profile (modules/shared/mihomo/render.nu, `--core` picks the dialect) from the same secrets,
under the same system user (UID 982), so the nftables kill switch needs no change.

## What differs

| | mihomo | Concord |
|---|---|---|
| Dashboard | served at `:9090/ui` | `external-ui` is not read. A static server serves metacubexd/zashboard on `127.0.0.1:9091`; enter the backend `127.0.0.1:9090` and the secret once. |
| `/restart`, `/upgrade` | work | answer 501. Use `systemctl restart concord` (polkit allows it for your user) or `systemctl reload concord` (SIGHUP). |
| `PATCH /configs` | most keys | mode, log-level, ipv6, allow-lan, tun and a few more; other keys answer 400. |
| TUN | gvisor stack | its own stack; `tun.stack` and `tun.inet6-address` are dropped (the IPv6 address `fdfe:dcba:9876::1/126` is added by Concord itself). |
| Tailscale on the phone | a `tailscale` proxy and `ts://` DNS | top-level `mesh.tailscale`, the built-in `TAILSCALE` outbound, MagicDNS resolved by the core. The proxy's `ip-version` and `udp` keys have no counterpart. |
| State | `/var/lib/mihomo` | home `/run/concord` (tmpfs); `clash-secret` and `nodes.gpg` stay in `/var/lib/mihomo` for both. A reboot forgets manual group picks. |
| Process names | read for `PROCESS-NAME` rules | read too, with `CAP_SYS_PTRACE` and `CAP_DAC_READ_SEARCH` on the unit (`services.concord.processLookup`, default on), and not inside a mount namespace (see `filesystemSandbox`). |

`concord-check` (modules/shared/mihomo/concord-check.nu) runs `concord -t` at every start and on every phone profile and
refuses anything above `info`: Concord skips unsupported nodes and keys with a warning and still starts.

## Switching

Build first; nothing below runs without you:

```
nixos-rebuild build --flake .#nixos
sudo nixos-rebuild switch --flake .#nixos        # with services.proxyCore = "concord"
```

Without a rebuild, between the two installed units: `sudo systemctl stop mihomo && sudo systemctl start concord`.
The kill switch rejects host egress while neither runs, so do not leave a gap: start the second unit right after stopping
the first. geekpro builds from GitHub: push first, and add any new nixos-config input to its flake's `follows`.

## Rollback

- `sudo systemctl stop concord && sudo systemctl start mihomo` (both units stay installed).
- `sudo nixos-rebuild switch --rollback`.
- A boot entry for the other core exists (`services.concord.alternateBootEntry`, a specialisation named after it).
- Mac mini: `sudo launchctl bootout system/org.nixos.concord`, set the two enables back, `darwin-rebuild switch`.
- Phone: re-import the mihomo profile (`mihomo-android --device redmi`) into ClashMetaForAndroid.

## Self-check after a switch

1. `systemctl status concord concord-dashboard`; the journal shows `[INFO] started` and no `[WARNING]` that `concord-check` did not already print.
2. `sudo systemctl show concord -p ExecMainStatus,NRestarts`; `ls -l /run/concord`: directory `0700`, files `0600`, owner `mihomo`.
3. Listeners: `ss -ltnp | rg '2017[0-4]|9090|9091'`.
4. HTTP, SOCKS, mixed, TUN: `curl -x http://127.0.0.1:20172 https://api.github.com`, `curl -x socks5h://127.0.0.1:20170 …`, and a plain `curl` through the TUN; the exit address must be the proxy's, not the home one.
5. DNS: `resolvectl status mihomo0` shows `198.18.0.2` and `~.`; `resolvectl query github.com` answers a real address from `mihomo0` (the profile uses `enhanced-mode: redir-host`, so there is no 198.18/15 fake address; the TUN's own address is 198.18.0.1).
6. IPv6: `ip -6 route show table 2022` has the TUN routes (`ip -6 route show dev mihomo0` only lists the kernel ones) and `ip -6 rule` sends lookups through table 2022; `curl -6 https://ipv6.icanhazip.com` must show the proxy's address or fail, never the CN one (plans/mihomo-ipv6.md).
7. Groups and rules: dashboard at http://127.0.0.1:9091 → `default` = `vless-pool`, `ai` = `vless-sg`; `curl -s -H "Authorization: Bearer $(sudo cat /var/lib/mihomo/clash-secret)" 127.0.0.1:9090/rules | jq '.rules | length'` equals the number of rules in the rendered profile (`jq '.rules | length' /run/concord/profile.json`).
8. Process rules: `/connections` `metadata.process` is filled for a download started by another user (for example `curl` run as your own user), and `PROCESS-NAME` rules match: with `processLookup` off the field stays empty for every process but Concord's own.
9. Kill switch: `sudo systemctl stop concord`, `curl -m 5 https://example.com` must fail; start it again.
10. Secrets: nothing under `/nix/store` contains node credentials (`rg -l <uuid> /nix/store/*concord*` finds nothing); `/run/secrets` modes unchanged.

## Memory and CPU against mihomo

Same workload for both (for example `curl -o /dev/null -x http://127.0.0.1:20172 <1 GB file>`), then:

```
systemctl show <unit> -p MemoryCurrent,MemoryPeak,CPUUsageNSec
ps -o rss,cputime,nlwp -p $(systemctl show <unit> -p MainPID --value)
```

Take the numbers at idle after 10 minutes, during the transfer, and after it. Concord's own opt-in watchdog
(`services.concord.extra.memoryWatchdog`) bounds its process if it grows.

## Opt-in features

All are off. They are options under `services.concord.extra` (and `services.macmini-concord.extra`), merged into the
profile before rendering and checked by `concord-check`. Enable one at a time.

| Option | Use here | Cost |
|---|---|---|
| `congestionController = "bbr"` | The TUN stack's own TCP is the first hop to a far VLESS node over a lossy home link; BBR v1 keeps throughput up there. | Concord's userspace stack only (not the nodes' own TCP); BBR v1 is aggressive against other flows on a shared LAN. Measure with the transfer above. |
| `memoryWatchdog` | The service is long-running and holds a large rule-set cache (geosite-cn has 110k entries). | It closes connections under pressure; `limitMiB` too low causes visible drops. |
| `mitm` + `modules` | Rewrite or block specific AI-client endpoints that the `ai` group already carries (ads, telemetry) with a Surge/Loon module. | Needs a CA that each client trusts (how a headless `concord run` creates and stores it was not exercised here, only that the profile keys pass `concord -t`); that CA key becomes a root of trust, and HTTPS for the listed hostnames is decrypted. Only list hostnames you accept that for. |
| `listeners` | A server inbound (for example anytls on a home port) to reach this host's proxy from the phone without the tailnet. | Opens a port; needs a firewall rule and a certificate, and `allow-lan` semantics change. |
| `processLookup` (on by default; set it to `false` to drop it) | `PROCESS-NAME` rules (`nix-daemon`, `tailscaled`, the Steam list) match. Concord reads `/proc/<pid>/fd` of the socket's owner, a directory only the owner may open. | Adds `CAP_SYS_PTRACE` and `CAP_DAC_READ_SEARCH` to the unit. Measured as UID 982 with `systemd-run`: neither works alone. `CAP_DAC_READ_SEARCH` lets this network-facing process read any file, including `/run/secrets` and ssh keys. With it off the `PROCESS-NAME` rules never match (the Steam list and `tailscaled` then go through the proxy). |
| `filesystemSandbox` | Hardens the unit (ProtectSystem=strict, PrivateTmp, ProtectKernel*). | Measured: in a mount namespace Concord does not name the process behind a connection, so `PROCESS-NAME` rules (Steam) stop matching. Only enable if you drop those rules. |
| `mesh.tailscale` (profile key) | Gives the core its own tailnet node, so a profile can reach tailnet peers through `TAILSCALE` without `tailscaled`. | A second device on the tailnet next to the host's `tailscaled`; it cannot take inbound connections or advertise routes (upstream lists both as unsupported), so it does not replace `tailscaled` for serving. The library is packaged (`pkgs/by-name/concord-tsnet/package.nix`) and sits beside the binary. |

## Known gaps

- Concord is v0.1.0+3. The NixOS default is Concord because the migration asks for it; a host with a failing self-check sets `services.proxyCore = "mihomo"`, and dropping the commit that flipped the default restores mihomo for every host. The same holds for the Mac mini (`services.macmini-concord` and `services.macmini-mihomo`).
- TUN, DNS and IPv6 were exercised on geekpro after the switch: proxy, SOCKS and TUN IPv4 exits agree, IPv6 is captured into the TUN and leaves from the HK server's address, and `resolvectl` shows `198.18.0.2` with `~.` on `mihomo0`. Items 7 to 10 of the self-check need root and have not been run.
- A listener or profile key that Concord ignores is reported by `concord-check`; `tun.auto-redirect` is dropped when it is false and kept when you set it.
- The Mac mini has no tmpfs, so Concord's home `/var/run/concord` is a root-only directory on disk (as mihomo's rendered config already was). The dashboard there is a launchd daemon on `127.0.0.1:9091`.
- FlClash on Android (v0.9.6, read from its `lib/common/task_mesh.dart`): the app removes the profile's `mesh` section and writes its own from its Tailscale settings, which are off by default. The imported profile's `tailnet` group lists `TAILSCALE`, so with the app's Tailscale off the core refuses it with `proxy group[2]: tailnet: 'TAILSCALE' not found`. Turn Tailscale on in the app (its Tailscale entry: enable, device name, sign in) before starting the profile. The profile's `mesh` hostname and any `TAILSCALE_AUTHKEY` do not reach the app. Enable "Allow IPv6" in FlClash's VPN options as in ClashMetaForAndroid.
