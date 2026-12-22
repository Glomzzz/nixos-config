# Keep the firewall and SSH login policy tied to the same device addresses,
# not the whole tailnet. The older node named redmi is not the phone in use.
{
  config,
  lib,
  username,
  ...
}:
let
  geekpro = {
    ipv4 = "100.121.203.5";
    ipv6 = "fd7a:115c:a1e0::8832:cb06";
  };
  redmi-1 = {
    ipv4 = "100.120.72.56";
    ipv6 = "fd7a:115c:a1e0::7f32:4839";
  };
  peers = [
    geekpro
    redmi-1
  ];
  ports = lib.concatMapStringsSep ", " toString config.services.openssh.ports;
in
{
  networking.firewall.extraInputRules = lib.concatMapStrings (peer: ''
    iifname "tailscale0" ip saddr ${peer.ipv4} tcp dport { ${ports} } accept
    iifname "tailscale0" ip6 saddr ${peer.ipv6} tcp dport { ${ports} } accept
  '') peers;

  services.openssh = {
    settings.AllowUsers = lib.concatMap (peer: [
      "${username}@${peer.ipv4}"
      "${username}@${peer.ipv6}"
    ]) peers;
    extraConfig = lib.mkAfter ''
      Match User ${username} Address ${geekpro.ipv4},${geekpro.ipv6}
        PasswordAuthentication yes
        StreamLocalBindUnlink yes
      Match User ${username} Address ${redmi-1.ipv4},${redmi-1.ipv6}
        PasswordAuthentication yes
        PubkeyAuthentication no
        DisableForwarding yes
    '';
  };

  # NixOS derives unixAuth from the global PasswordAuthentication (no), not
  # the Match blocks. Keep the account password check available to them.
  security.pam.services.sshd.unixAuth = lib.mkForce true;
}
