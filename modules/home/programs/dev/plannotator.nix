# Plannotator (`plannotator`): visual plan and code review for coding agents. Installed
# on every host, one build per platform (pkgs/by-name/plannotator/package.nix).
#
# Remote mode binds the review servers (plan review, code review, annotate) on 0.0.0.0 instead
# of 127.0.0.1, so another device can open them: on the home LAN, the tailnet, and on the Mac
# also through the Zero Trust route (http://mac.route.glomzzz.com:<port>, see
# hosts/darwin/macmini/plannotator-inbox.nix for the firewall entry that allows it).
# PLANNOTATOR_PORT fixes them to a small range, one port per open review, so several Pi sessions
# can each hold one; a single port would allow only one open review at a time. The Inbox ignores
# both and stays on 127.0.0.1. Remote mode also turns off live app annotation (annotating a
# running http://localhost app); --static snapshots still work.
#
# A review server refuses a Host it was not told about (403 host_not_allowed): the address the
# CLI prints is loopback, so a device opens the review under another name and that name has to be
# admitted here. Private addresses go through without this; these are the names they arrive
# under. `.glomzzz.com` covers mac.route.glomzzz.com, the Zero Trust route to the Mac. The
# host-specific extraAllowedHosts (such as the tailnet MagicDNS short name "zephyrus") is shared
# with the Inbox so the two Plannotator servers admit the same names.
#
# The Linux firewall opens this range only on the tailnet and the approved home LAN, in
# hosts/nixos/zephyrus/nixos/core/networking.nix, which reads PLANNOTATOR_PORT from here.
{
  lib,
  osConfig,
  pkgs,
  ...
}: let
  allowedHosts =
    [
      osConfig.networking.hostName # the machine's own hostname
      "${osConfig.networking.hostName}.local" # mDNS on the home LAN
      ".ts.net" # MagicDNS full name
      ".glomzzz.com" # the Zero Trust hostnames, such as mac.route.glomzzz.com
    ]
    ++ osConfig.services.plannotator-inbox.extraAllowedHosts; # tailnet short name and addresses
in {
  home.packages = [pkgs.plannotator];

  home.sessionVariables = {
    PLANNOTATOR_REMOTE = "1";
    # Starts at 19432, upstream's remote-mode default port.
    PLANNOTATOR_PORT = "19432-19439";
    PLANNOTATOR_ALLOWED_HOSTS = lib.concatStringsSep "," allowedHosts;
  };
}
