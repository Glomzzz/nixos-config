# Desktop-only SSH password authentication and stream-local socket unlinking. The shared openssh
# module (modules/nixos/services/openssh.nix) runs sshd without opening its port; the configured
# SSH ports are opened in hosts/nixos/geekpro/nixos/core/networking.nix. The shared module also
# turns password authentication off whenever the user has authorized keys, which is true here. This
# machine keeps the YubiKey enrolled and additionally accepts glom's account password, so the
# setting is forced back on for this host only. StreamLocalBindUnlink lets sshd replace a stale
# forwarded GPG agent socket (S.gpg-agent.zephyrus) when Zephyrus reconnects.
{ lib, ... }:
{
  services.openssh.settings = {
    PasswordAuthentication = lib.mkForce true;
    StreamLocalBindUnlink = true;
  };
}
