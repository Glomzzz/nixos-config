# Shell logins from Geekpro run this after Nushell loads its normal
# environment. Do not replace the desktop's systemd-managed gpg-agent socket.
{ username, ... }:
let
  identity = import (../../../../../users + "/${username}/openpgp.nix");
in
{
  # Home Manager sets GNUPGHOME back to ~/.gnupg at each interactive Nu
  # startup. Restore the login's choice in child shells (including Zellij
  # panes), never just because another session has a live forward.
  programs.nushell.extraEnv = ''
    if ($env.GEEKPRO_GNUPGHOME? | is-not-empty) {
        $env.GNUPGHOME = $env.GEEKPRO_GNUPGHOME
    }
  '';

  programs.nushell.extraConfig = ''
    def --env use-geekpro-yubikey [] {
        let home = ($env.XDG_RUNTIME_DIR | path join gnupg-geekpro)
        let forward = ($env.XDG_RUNTIME_DIR | path join gnupg S.gpg-agent.geekpro)
        let probe = (^gpg-connect-agent -S $forward 'GETINFO version' /bye | complete)
        if $probe.exit_code != 0 or not ($probe.stdout | lines | any { |line| $line starts-with 'D ' }) {
            print -e 'Geekpro GPG agent unavailable. Check gpg-agent-extra.socket on Geekpro and reconnect.'
            exit 1
        }
        ^mkdir -p -m 700 $home
        $env.GNUPGHOME = $home
        let socket = (^gpgconf --list-dirs agent-socket)
        ^ln -sfnT $forward $socket
        "no-autostart\n" | save -f ($home | path join gpg.conf)
        ^gpg --batch --quiet --import ${identity.publicKeyFile}
        $env.GEEKPRO_GNUPGHOME = $home
    }
  '';
}
