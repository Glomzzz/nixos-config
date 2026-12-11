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
  // {rules = builtins.filter (rule: !desktopOnlyRule rule) desktop.rules;}
