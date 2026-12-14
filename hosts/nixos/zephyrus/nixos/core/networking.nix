# Tailnet and approved home-LAN access to WiVRn, mDNS and Steam Remote Play, and
# approved home-LAN access to the Plannotator review servers and the Inbox LAN
# socket. The Plannotator tailnet half is not here: it is shared by every host in
# modules/services/nixos/plannotator-firewall.nix.
# @home-lan-interfaces is maintained by home-firewall-sync in
# modules/nixos/core/networking.nix.
{
  config,
  username,
  ...
}: let
  hm = config.home-manager.users.${username};
  # The port range the review servers bind; modules/home/programs/dev/plannotator.nix sets it.
  plannotatorPorts = hm.home.sessionVariables.PLANNOTATOR_PORT;
  # The Inbox's LAN socket; modules/services/home/plannotator-inbox.nix sets it.
  plannotatorInboxPort = hm.systemd.user.sockets.plannotator-inbox-lan.Socket.ListenStream;
  serviceTCPPorts = "{ 9757, 27036, 27037 }";
  # The same set plus the Plannotator ports, which only the approved home profiles get from
  # this host: the tailnet grant is shared and lives in modules/services/nixos/plannotator-firewall.nix.
  lanTCPPorts = "{ 9757, 27036, 27037, ${plannotatorPorts}, ${plannotatorInboxPort} }";
  serviceUDPPorts = "{ 5353, 9757, 10400, 10401, 27036 }";
  # Subnets of the approved home profiles in modules/nixos/core/networking.nix.
  homeLanSubnets = "{ 192.168.50.0/24, 192.168.1.0/24 }";
in {
  networking.firewall.extraInputRules = ''
    iifname "tailscale0" tcp dport ${serviceTCPPorts} accept
    iifname "tailscale0" udp dport ${serviceUDPPorts} accept
    iifname "tailscale0" udp dport 27031-27035 accept
    iifname @home-lan-interfaces ip saddr ${homeLanSubnets} tcp dport ${lanTCPPorts} accept
    iifname @home-lan-interfaces ip saddr ${homeLanSubnets} udp dport ${serviceUDPPorts} accept
    iifname @home-lan-interfaces ip saddr ${homeLanSubnets} udp dport 27031-27035 accept
    iifname @home-lan-interfaces ip6 saddr fe80::/10 tcp dport ${lanTCPPorts} accept
    iifname @home-lan-interfaces ip6 saddr fe80::/10 udp dport ${serviceUDPPorts} accept
    iifname @home-lan-interfaces ip6 saddr fe80::/10 udp dport 27031-27035 accept
  '';
}
