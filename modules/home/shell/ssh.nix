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
  installPrivateSshConfig = nuApplication {
    name = "install-private-ssh-config";
    runtimeInputs = [pkgs.coreutils];
    file = ./install-private-ssh-config.nu;
  };
in {
  programs.ssh = {
    enable = true;
    enableDefaultConfig = false;
    settings = {
      "*" = {
        IdentitiesOnly = true;
        IdentityFile = "~/.ssh/yubikey-openpgp.pub";
      };
      # A public IdentityFile selects the matching private key in gpg-agent.
      # Avoid silently falling back to unrelated software keys in the agent.
      "macmini mac-mini" = {
        # YubiKey OpenPGP authentication key: PIN plus touch per connection.
        hostname = "mac-mini";
        proxyCommand = "${pkgs.ssh-proxy-mac-mini}/bin/ssh-proxy-mac-mini %p %h";
        serverAliveInterval = 30;
        serverAliveCountMax = 3;
      };
    };
  };

  home.file = {
    ".ssh/config".force = true;
    ".ssh/yubikey-openpgp.pub".source = identity.sshPublicKeyFile;
  };

  home.activation.installPrivateSshConfig = lib.hm.dag.entryAfter ["linkGeneration"] ''
    run ${installPrivateSshConfig}/bin/install-private-ssh-config
  '';
}
