# Laptop firewall trust

The NixOS nftables rules no longer treat every private-address network as home.
The streaming/discovery ports previously allowed for WiVRn/Steam/mDNS, and the
Plannotator review servers' port range (`PLANNOTATOR_PORT` in
`modules/home/programs/dev/plannotator.nix`), and the Plannotator Inbox LAN
socket (port 34802, `services.plannotator-inbox.lanPort` in `modules/shared/plannotator-inbox.nix`), are limited to:

- `tailscale0`, with tailnet access policy still administered in Tailscale;
- interfaces currently using the approved home NetworkManager profiles, with
  IPv4 sources in `192.168.50.0/24` or `192.168.1.0/24`, or IPv6 link-local
  sources.

The Plannotator half is split: `modules/nixos/services/plannotator-firewall.nix`
admits the review range and the Inbox port on `tailscale0` on every NixOS host,
and only the approved-profile half is this laptop's
(`hosts/nixos/zephyrus/nixos/core/networking.nix`). A host that opens
Plannotator by a tailnet short name or by address rather than by its full name
states that name or address in `services.plannotator-inbox.extraAllowedHosts`:
the Inbox and the review servers answer exact names and `.suffix` patterns, and
`*` would turn the check off.

On Zephyrus and GeekPro, Plannotator can write or remove its own login unit in
`~/.config/systemd/user/`. Home Manager supplies a lower-priority fallback in
`~/.local/share/systemd/user/plannotator-inbox.service` so that systemd can
restart the Inbox even when the app's unit disappears. The fallback does not
enable login startup. The same `connect.conf` drop-in pins the installed CLI for
both units. The Inbox, activation check and LAN forwarder use the same XDG data
home so the status checks see the same server as the user's shell.

After user units reload, `modules/shared/plannotator-inbox/follow.nu` compares the serving PID with
`plannotator-inbox.service`'s `MainPID` and its version with the installed CLI.
A detached Inbox is stopped before systemd takes over, even if the unit is idle.
An outdated managed Inbox is restarted by systemd directly. A clean stop is
respected; a missing or masked unit never triggers a stop. The Mac mini uses
the same check with [launchd](macmini.md).

The approved UUIDs are declared in `modules/nixos/core/networking.nix`:

- `77cdd16f-65e8-4dec-80cc-72ceb2b1700b`: home Wi-Fi, `sudo connect-me`;
- `da787781-5e46-43f9-b083-cea4b5f48533`: home Wi-Fi 5 GHz, `sudo connect-me_5G`
  (same router and `192.168.50.0/24` subnet);
- `72d3039f-b16e-3e34-8f8c-450eea674357`: `Wired connection 1`, the home adapter;
- `3de52b45-b0a6-4271-a1d0-03b956fb002b`: Wi-Fi `GoJonnyGoGo`
  (`192.168.1.0/24` subnet).

These are profile approvals, **not network authentication**. A wired profile can
follow the adapter elsewhere, and another network can use the same subnet. Use
an unapproved profile outside home; remove the wired approval if that adapter
travels. No broad RFC1918, CGNAT-source, or ULA-source exception remains. IPv6
ULA/global LAN service access is deliberately not assumed without a known prefix.

A NetworkManager dispatcher reconciles the `home-lan-interfaces` set and removes
an interface before normal disconnect. A boot service, post-firewall-reload
reconciliation, and minute timer repair missed events. Reconciliation serializes
updates and changes only this set in an atomic nftables transaction. A failed
NetworkManager query empties it. A new ruleset always starts with an empty set;
it never embeds a previously active interface as permanent trust.

This configuration does not run `nmcli connection modify` or change Wi-Fi
credentials. An already-connected flow can remain accepted by normal conntrack
state; these rules primarily govern new inbound connections. Tailscale also
manages its own netfilter rules; these NixOS exceptions do not replace tailnet
ACLs/grants or claim to enumerate every effective accept rule.

SSH is a separate exception. `hosts/nixos/zephyrus/nixos/services/openssh.nix`
admits only Geekpro and `redmi-1` on `tailscale0`, not the physical LAN.
Only `glom` may log in. Update the device's IPv4 and IPv6 addresses there if
it rejoins the tailnet as a new node.

- From Geekpro, `ssh zephyrus` opens a shell with
  [YubiKey forwarding](yubikey.md#card-on-geekpro-signing-on-zephyrus).
- From `redmi-1` (not the older `redmi` node), connect to `glom@100.116.23.53`
  on port 22 with the laptop account password. SSH forwarding is disabled for
  the phone.

After building/reviewing and activating:

```sh
nmcli -t -f NAME,UUID,DEVICE connection show --active
sudo nft list set inet nixos-fw home-lan-interfaces
journalctl -u home-firewall-sync
```

Verify that the set follows approved profile connect/disconnect events and is
empty on an unapproved profile. Preserve another recovery path before changing
network/firewall policy.
