# Desktop-only SSH access. The shared openssh module (modules/nixos/services/openssh.nix)
# runs sshd without opening its port. Here the configured ports are opened on this
# machine only. The shared firewall module forces allowedTCPPorts to an empty list,
# which would discard openFirewall's default-priority list, so the ports are set with
# mkForce to merge with that empty list.
#
# The shared module also turns password authentication off whenever the user has
# authorized keys (`PasswordAuthentication = !hasAuthorizedKeys`), which is true here.
# This machine keeps the YubiKey enrolled and additionally accepts glom's account
# password, so the setting is forced back on for this host only.
{
  config,
  lib,
  ...
}:
{
  networking.firewall.allowedTCPPorts = lib.mkForce config.services.openssh.ports;

  services.openssh.settings.PasswordAuthentication = lib.mkForce true;
}
