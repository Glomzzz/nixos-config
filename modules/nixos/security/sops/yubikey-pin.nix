{
  hostname,
  lib,
  secretFiles,
  username,
  ...
}: let
  # The PIN relay is opt-in per host: only a host whose secrets flake has a `<hostname>-yubikey-pin`
  # entry has one, and a host without it must not fail evaluation.
  name = "${hostname}-yubikey-pin";
  secretFile = secretFiles.hosts.${name} or null;
in
  # Permit building the provisioning command before the PIN has been enrolled.
  lib.mkIf (secretFile != null && builtins.pathExists secretFile) {
    sops.secrets."yubikey/openpgp-user-pin" = {
      sopsFile = secretFile;
      key = "openpgp_user_pin";
      owner = username;
      mode = "0400";
    };
  }
