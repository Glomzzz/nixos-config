# Linux part of the OpenPGP setup (shared part: openpgp.nix): the saved-PIN relay and its
# pinentry, and commit signing with the card's signing subkey.
{
  config,
  lib,
  pkgs,
  hostname,
  username,
  ...
}: let
  identity = import (../../../../users + "/${username}/openpgp.nix");
  signingReady = identity.signingKey != null && identity.publicKeyFile != null;
  pinentry = import ./yubikey-pin/package.nix {
    inherit pkgs;
  };
  saveYubikeyPin = import ./yubikey-pin/provision.nix {
    inherit pkgs hostname username;
  };
  gpg = lib.getExe config.programs.gpg.package;
in {
  imports = [(import ./yubikey-pin/relay.nix {inherit pkgs; inherit (identity) cardSerial;})];
  home.packages = [saveYubikeyPin];

  assertions = [
    {
      assertion = builtins.match "[0-9]{1,8}" identity.cardSerial != null;
      message = "OpenPGP cardSerial must be the public decimal YubiKey serial for automatic user-PIN entry.";
    }
    {
      assertion =
        identity.signingKey
        == null
        || builtins.match "([0-9A-Fa-f]{40}|[0-9A-Fa-f]{64})!" identity.signingKey != null;
      message = "OpenPGP signingKey must be a full signing-subkey fingerprint followed by !.";
    }
    {
      assertion = (identity.signingKey == null) == (identity.publicKeyFile == null);
      message = "Configure both OpenPGP signingKey and publicKeyFile, or leave both null until provisioned.";
    }
  ];

  programs = {
    gpg.settings = lib.mkIf signingReady {
      default-key = identity.signingKey;
    };

    # Do not enable broken signing or select an unrelated software key by email
    # before the public certificate and exact card signing subkey are configured.
    # Commits and tags stay unsigned; `git commit -S` signs one explicitly.
    # Plain `git push` never signs (git has no push-time batch signing);
    # `jj git push` does, via revsets.git-sign-on-push below.
    git.signing = lib.mkIf signingReady {
      format = "openpgp";
      key = identity.signingKey;
      signer = gpg;
      signByDefault = false;
    };
    jujutsu.settings = lib.mkIf signingReady {
      signing = {
        backend = "gpg";
        key = identity.signingKey;
        backends.gpg.program = gpg;
        # Create and rewrite unsigned; sign at push so the card touch is batched.
        behavior = "drop";
      };
      # Sign unsigned outgoing mutable commits authored by us, at push time.
      revsets.git-sign-on-push = "~signed() & mine()";
    };
  };

  # Explicit opt-in saved-PIN provider; all unrelated prompts fall back to Qt.
  services.gpg-agent.pinentry.package = pinentry;
}
