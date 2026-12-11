# OpenPGP card (YubiKey) setup shared by every host: gpg with the public certificate, scdaemon
# over PC/SC, and gpg-agent with SSH support. Commit signing and the saved-PIN relay are Linux-only
# (openpgp-linux.nix); the Mac mini signs commits with its own key, not the card.
{
  lib,
  pkgs,
  username,
  ...
}: let
  identity = import (../../../../users + "/${username}/openpgp.nix");
  signingReady = identity.signingKey != null && identity.publicKeyFile != null;
in {
  programs.gpg = {
    enable = true;
    # Use pcscd rather than grabbing USB, but retain exclusive card access.
    # Shared access can lose PIN verification between operations (GnuPG T7041).
    # Release scdaemon before OpenPGP management with ykman; see docs/yubikey.md.
    scdaemonSettings = {
      disable-ccid = true;
    };
    publicKeys = lib.optional signingReady {
      source = identity.publicKeyFile;
      trust = "ultimate";
    };
  };

  services.gpg-agent = {
    enable = true;
    enableScDaemon = true;
    # Home Manager exports the socket to shells, systemd and D-Bus. The card's
    # authentication key is exposed automatically after card discovery.
    enableSshSupport = true;
    # Keep generic desktop/password-manager caching off. On Linux the saved card PIN
    # is a deliberate exception, supplied only by the serial-scoped helper.
    noAllowExternalCache = true;
    # macOS asks with the native dialog; Linux uses the saved-PIN provider (openpgp-linux.nix).
    pinentry.package = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin pkgs.pinentry_mac;
  };
}
