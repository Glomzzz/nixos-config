# Linux part of the OpenPGP setup (shared part: openpgp.nix): the saved-PIN relay and its
# pinentry, and commit signing with the card's signing subkey.
{
  config,
  lib,
  pkgs,
  hostname,
  username,
  ...
}:
let
  identity = import (../../../../users + "/${username}/openpgp.nix");
  signingReady = identity.signingKey != null && identity.publicKeyFile != null;
  pinentry = import ./yubikey-pin/package.nix {
    inherit pkgs;
  };
  saveYubikeyPin = import ./yubikey-pin/provision.nix {
    inherit pkgs hostname username;
  };
in
{
  imports = [
    (import ./yubikey-pin/relay.nix {
      inherit pkgs;
      inherit (identity) cardSerial;
    })
  ];
  home.packages = [ saveYubikeyPin ];

  assertions = [
    {
      assertion = builtins.match "[0-9]{1,8}" identity.cardSerial != null;
      message = "OpenPGP cardSerial must be the public decimal YubiKey serial for automatic user-PIN entry.";
    }
    {
      assertion =
        identity.signingKey == null
        || builtins.match "([0-9A-Fa-f]{40}|[0-9A-Fa-f]{64})!" identity.signingKey != null;
      message = "OpenPGP signingKey must be a full signing-subkey fingerprint followed by !.";
    }
    {
      assertion = (identity.signingKey == null) == (identity.publicKeyFile == null);
      message = "Configure both OpenPGP signingKey and publicKeyFile, or leave both null until provisioned.";
    }
  ];

  programs.gpg.settings = lib.mkIf signingReady {
    default-key = identity.signingKey;
  };

  # Explicit opt-in saved-PIN provider; all unrelated prompts fall back to Qt.
  services.gpg-agent.pinentry.package = pinentry;
}
