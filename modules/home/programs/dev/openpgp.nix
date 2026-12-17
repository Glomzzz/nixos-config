# OpenPGP card (YubiKey) setup shared by every host: gpg with the public certificate, scdaemon
# over PC/SC, and gpg-agent with SSH support. Commit signing and the saved-PIN relay are Linux-only
# (openpgp-linux.nix). Commits are signed only with the YubiKey; on the Mac mini that will go through
# SSH forwarding from the laptop, which is not set up yet.
{
  config,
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
    # The restricted extra socket is the SSH RemoteForward target for remote
    # hosts that sign through this machine's card.
    enableExtraSocket = true;
    # Keep generic desktop/password-manager caching off. On Linux the saved card PIN
    # is a deliberate exception, supplied only by the serial-scoped helper.
    noAllowExternalCache = true;
    # macOS asks with the native dialog; Linux uses the saved-PIN provider (openpgp-linux.nix).
    pinentry.package = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin pkgs.pinentry_mac;
  };

  # Home Manager starts gpg-agent on macOS as `gpg-agent --supervised` with launchd sockets, but
  # supervised mode only takes systemd's LISTEN_FDS, so it exits with status 2 and launchd retries
  # every few seconds. On Darwin the job instead starts the agent once at login on its standard
  # ~/.gnupg sockets, the ones SSH_AUTH_SOCK points to, and exits.
  launchd.agents.gpg-agent.config = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
    ProgramArguments = lib.mkForce [
      "${config.programs.gpg.package}/bin/gpgconf"
      "--launch"
      "gpg-agent"
    ];
    Sockets = lib.mkForce null;
    KeepAlive = lib.mkForce false;
    RunAtLoad = lib.mkForce true;
    # Keep the daemonized agent when this short job exits.
    AbandonProcessGroup = true;
  };
}
