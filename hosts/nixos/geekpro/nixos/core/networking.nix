# GeekPro-specific firewall rules. The shared firewall module (modules/nixos/core/networking.nix)
# forces the global port lists to []. SSH is accepted on every interface, preserving the old
# geekpro openssh.nix rule. Aiknowledge's API (8090), collaboration (1234) and web client (4173)
# ports, and the mihomo-android qrcp QR server port (9001), are accepted only on the Wi-Fi
# interface wlp4s0, the desktop's only LAN link.
{ config, lib, ... }:
let
  sshPorts = lib.concatMapStringsSep ", " toString config.services.openssh.ports;
in
{
  networking.firewall.extraInputRules = ''
    tcp dport { ${sshPorts} } accept
    iifname "wlp4s0" tcp dport { 8090, 1234, 4173, 9001 } accept
  '';
}
