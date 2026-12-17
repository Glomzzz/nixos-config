{
  lib,
  pkgs,
  username,
  ...
}: let
  identity = import (../../../users + "/${username}/openpgp.nix");
  nuApplication = import ./nu-application.nix {
    inherit pkgs;
    nushell = pkgs.nushell;
  };
  # The OpenSSH client with a POSIX SHELL for the remote session, as nushell's ssh. Written from Nix because the
  # shell is a store path. The rest argument names the completer in dotfiles/nushell/completions.nu: a def hides its
  # command from nushell's completers, so the wrapper has to name one.
  sshNu = pkgs.writeText "ssh.nu" ''
    def --wrapped ssh [...rest: string@nu-complete-external] {
        with-env {SHELL: "${pkgs.runtimeShell}"} { ^ssh ...$rest }
    }
  '';
  installPrivateSshConfig = nuApplication {
    name = "install-private-ssh-config";
    runtimeInputs = [pkgs.coreutils];
    file = ./install-private-ssh-config.nu;
  };
in {
  programs.ssh = {
    enable = true;
    enableDefaultConfig = false;
    # colima writes its VM's host entry here; `ssh colima` and the docker context read it.
    includes = lib.optionals pkgs.stdenv.hostPlatform.isDarwin ["~/.colima/ssh_config"];
    settings =
      {
        "*" = {
          IdentitiesOnly = true;
          # The YubiKey sits on the laptop, so the Mac mini also offers its own unencrypted software key.
          # The YubiKey stays first; ssh skips it when gpg-agent does not hold it.
          IdentityFile =
            ["~/.ssh/yubikey-openpgp.pub"]
            ++ lib.optional pkgs.stdenv.hostPlatform.isDarwin "~/.ssh/id_ed25519";
        };
      }
      # A public IdentityFile selects the matching private key in gpg-agent.
      # Avoid silently falling back to unrelated software keys in the agent.
      # The Mac mini entry is for reaching it from Linux; its proxy helper uses glibc getent and iproute2.
      // lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
        "macmini mac-mini" = {
          # Unattended administration from the laptop. The agent is switched off for this host
          # because ssh offers agent keys before file keys, so with the agent on it authenticates
          # with the YubiKey and waits for a touch even though this key is listed first.
          # The Mac authorizes the key from the home LAN and the tailnet only. To reach the Mac
          # with the card instead, override the setting: `ssh -o IdentityAgent=$SSH_AUTH_SOCK
          # -i ~/.ssh/yubikey-openpgp.pub mac-mini`.
          identityAgent = "none";
          identityFile = ["~/.ssh/id_ed25519_macmini"];
          hostname = "mac-mini";
          proxyCommand = "${pkgs.ssh-proxy-mac-mini}/bin/ssh-proxy-mac-mini %p %h";
          serverAliveInterval = 30;
          serverAliveCountMax = 3;
          # Forward gpg-agent requests to the laptop's restricted socket for YubiKey commit signing.
          exitOnForwardFailure = false;
          remoteForward = "/Users/glom/.gnupg/S.gpg-agent /run/user/1000/gnupg/S.gpg-agent.extra";
        };
        geekpro = {
          # Unattended administration from the laptop, for the same reason as mac-mini. The
          # desktop authorizes the key from the home LAN and the tailnet only.
          identityAgent = "none";
          identityFile = ["~/.ssh/id_ed25519_geekpro"];
          # Forward gpg-agent requests to the laptop's restricted socket for YubiKey commit signing.
          exitOnForwardFailure = false;
          remoteForward = "/run/user/1000/gnupg/S.gpg-agent /run/user/1000/gnupg/S.gpg-agent.extra";
        };
      };
  };

  # nu_scripts has an ssh module; the wrapper takes the name instead.
  programs.nushell.commandCompletions.ssh.file = sshNu;

  home.file = {
    ".ssh/config".force = true;
    ".ssh/yubikey-openpgp.pub".source = identity.sshPublicKeyFile;
  };

  home.activation.installPrivateSshConfig = lib.hm.dag.entryAfter ["linkGeneration"] ''
    run ${installPrivateSshConfig}/bin/install-private-ssh-config
  '';
}
