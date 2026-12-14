# The phone variant of the mihomo base (plans/android-mihomo.md). It is derived from base.nix, so the
# route rules, DNS policy and rule providers come from one source. Only the desktop host's own parts go:
# its local listeners, its controller and TUN, and the rules that match desktop processes or those
# listeners. ClashMetaForAndroid runs its own TUN and controller on the phone.
{
  lib,
  dashboard,
}: let
  desktop = import ../../../shared/mihomo/base.nix {inherit dashboard;};
  desktopOnlyKeys = [
    "mixed-port"
    "socks-port"
    "port"
    "bind-address"
    "listeners"
    "allow-lan"
    "external-controller"
    "external-controller-cors"
    "external-ui"
    "tun"
  ];
  desktopOnlyRule = rule:
    lib.hasPrefix "PROCESS-NAME," rule
    || lib.hasPrefix "IN-NAME," rule
    || lib.hasPrefix "AND,((IN-PORT," rule;
in
  builtins.removeAttrs desktop desktopOnlyKeys
  // {
    rules = builtins.filter (rule: !desktopOnlyRule rule) desktop.rules;
    # The phone stays IPv4-only: capturing IPv6 there changes what ClashMetaForAndroid's own TUN
    # does on every network, which is a separate decision (plans/mihomo-ipv6.md).
    ipv6 = false;
    dns = desktop.dns // {ipv6 = false;};
    # No system tailscaled on the phone, so mihomo's own tailscale outbound (tsnet) is the only way into the
    # tailnet: the tailnet ranges and ts.net names go to it instead of DIRECT. render.nu turns this into the
    # proxy node, the group the tailnet rules point at, and the MagicDNS policy for those names. The node logs
    # in with an interactive URL on first use, so the profile carries no auth key. The group also offers
    # DIRECT, for when the phone is on the home LAN and the tailnet is not needed.
    # A short name never reaches the tailnet resolver on its own: mihomo has no search domain, so "mac-mini" would be
    # asked of the public resolver and fail. These names get the tailnet resolver and a rule of their own; add the
    # hosts you actually type here, under the name the console gives them (zephyrus is the laptop, geekpro the
    # geekpro; neither matches its local hostname).
    x-tailnet = {
      group = "tailnet";
      domains = ["ts.net"];
      hosts = ["mac-mini" "zephyrus" "geekpro"];
      proxy = {
        "ip-version" = "ipv4-prefer";
        udp = true;
      };
    };
  }
