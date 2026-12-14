# Plannotator over the tailnet, on every NixOS host: the review servers (plan review, code review,
# annotate) on the PLANNOTATOR_PORT range, and the Inbox on the port its socket publishes.
#
# The services are shared, so their ports are the same everywhere: modules/home/programs/dev/plannotator.nix
# sets PLANNOTATOR_REMOTE=1 and PLANNOTATOR_PORT for every host, which binds the review servers on
# 0.0.0.0, and modules/services/home/plannotator-inbox.nix publishes the loopback Inbox through a
# socket on 34802. modules/nixos/core/networking.nix forces allowedTCPPorts and allowedUDPPorts to
# [], so this rule is what admits them.
#
# Home-LAN access stays with the host that has an approved home profile
# (hosts/nixos/zephyrus/nixos/core/networking.nix). Nothing here opens a private range.
{
  config,
  username,
  ...
}: let
  hm = config.home-manager.users.${username};
  # The range the review servers bind, for example 19432-19439.
  reviewPorts = hm.home.sessionVariables.PLANNOTATOR_PORT;
  # The port the Inbox is published on; the Inbox itself stays on loopback.
  inboxPort = hm.systemd.user.sockets.plannotator-inbox-lan.Socket.ListenStream;
in {
  networking.firewall.extraInputRules = ''
    iifname "tailscale0" tcp dport { ${reviewPorts}, ${inboxPort} } accept
  '';
}
