# The Mac mini is reached with this host's own software key: ~/.ssh/id_ed25519, the key that
# users/glom/ssh/authorized-keys.nix authorizes on every NixOS host and that the Mac's
# authorized_keys now accepts from the tailnet. The shared modules/home/shell/ssh.nix entry
# names ~/.ssh/id_ed25519_macmini, which exists only on the laptop, so ssh found no file
# identity here and fell back to the YubiKey: every connection needed the card. identityAgent
# "none" and the ssh-proxy-mac-mini ProxyCommand stay as the shared entry sets them.
# StepAI SSH hosts come from the sops template in hosts/nixos/geekpro/nixos/stepai/sops.nix; only
# the stepai alias forwards the SSH agent. Both directions between Geekpro and Zephyrus use
# separate GnuPG sockets so neither machine's local gpg-agent.socket is replaced.
{
  lib,
  osConfig,
  username,
  ...
}:
let
  identity = import (../../../../../users + "/${username}/openpgp.nix");
in
{
  programs.ssh = {
    includes = [ osConfig.sops.templates."stepai-ssh".path ];
    settings = {
      "macmini mac-mini".identityFile = lib.mkForce [ "~/.ssh/id_ed25519" ];
      zephyrus = {
        identityAgent = "none";
        identityFile = [ "~/.ssh/id_ed25519" ];
      };
      # RemoteCommand conflicts with explicit commands and file transfers.
      "Match originalhost zephyrus sessiontype shell" = {
        remoteForward = "/run/user/1000/gnupg/S.gpg-agent.geekpro /run/user/1000/gnupg/S.gpg-agent.extra";
        exitOnForwardFailure = true;
        requestTTY = "yes";
        remoteCommand = "exec nu --login --execute use-geekpro-yubikey";
      };
      stepai = {
        ForwardAgent = true;
      };
    };
  };

  # Home Manager sets GNUPGHOME back to ~/.gnupg at each interactive Nu
  # startup. Restore the login's choice in child shells (including Zellij
  # panes), never just because another session has a live forward.
  programs.nushell.extraEnv = ''
    if ($env.ZEPHYRUS_GNUPGHOME? | is-not-empty) {
        $env.GNUPGHOME = $env.ZEPHYRUS_GNUPGHOME
    }
  '';

  programs.nushell.extraConfig = ''
    # Zephyrus calls this at login even when the card has moved to Geekpro.
    # Ask the live card for slot 1: the agent can retain a stub after removal.
    def --env use-zephyrus-yubikey [--force] {
        if not $force {
            let local = ($env.HOME | path join .gnupg)
            let card = (^timeout 3s gpg-connect-agent --homedir $local 'SCD GETATTR KEY-FPR' /bye | complete)
            if $card.exit_code == 0 and ('S KEY-FPR 1 ${lib.removeSuffix "!" identity.signingKey}' in ($card.stdout | lines)) {
                hide-env -i ZEPHYRUS_GNUPGHOME
                $env.GNUPGHOME = $local
                return
            }
        }

        let home = ($env.XDG_RUNTIME_DIR | path join gnupg-zephyrus)
        let forward = ($env.XDG_RUNTIME_DIR | path join gnupg S.gpg-agent.zephyrus)
        let probe = (^gpg-connect-agent -S $forward 'GETINFO version' /bye | complete)
        if $probe.exit_code != 0 or not ($probe.stdout | lines | any { |line| $line starts-with 'D ' }) {
            print -e 'Zephyrus GPG agent unavailable. Check gpg-agent-extra.socket on Zephyrus and reconnect.'
            exit 1
        }
        ^mkdir -p -m 700 $home
        $env.GNUPGHOME = $home
        let socket = (^gpgconf --list-dirs agent-socket)
        ^ln -sfnT $forward $socket
        "no-autostart\n" | save -f ($home | path join gpg.conf)
        ^gpg --batch --quiet --import ${identity.publicKeyFile}
        $env.ZEPHYRUS_GNUPGHOME = $home
    }
  '';
}
