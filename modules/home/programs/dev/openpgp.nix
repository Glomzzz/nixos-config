# OpenPGP card (YubiKey) setup shared by every host: gpg with the public certificate, scdaemon
# over PC/SC, gpg-agent with SSH support, and commit signing configuration. The saved-PIN relay
# and its pinentry are Linux-only (openpgp-linux.nix). Commits are signed only with the YubiKey;
# remote hosts reach it through the laptop's SSH-forwarded extra socket.
{
  config,
  lib,
  pkgs,
  username,
  ...
}:
let
  identity = import (../../../../users + "/${username}/openpgp.nix");
  signingReady = identity.signingKey != null && identity.publicKeyFile != null;
  gpg = lib.getExe config.programs.gpg.package;
in
{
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

  # Do not enable broken signing or select an unrelated software key by email
  # before the public certificate and exact card signing subkey are configured.
  # Commits and tags stay unsigned; `git commit -S` signs one explicitly.
  # Plain `git push` never signs (git has no push-time batch signing);
  # `jj git push` does, via revsets.git-sign-on-push below.
  programs.git.signing = lib.mkIf signingReady {
    format = "openpgp";
    key = identity.signingKey;
    signer = gpg;
    signByDefault = false;
  };

  programs.jujutsu.settings = lib.mkIf signingReady {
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
