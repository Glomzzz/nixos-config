{
  inputs,
  specialArgs,
  username,
  pkgs,
  ...
}: let
  nuApplication = import ../../home/shell/nu-application.nix {
    inherit pkgs;
    nushell = pkgs.nushell;
  };
  userRoot = ../../../users + "/${username}";
  backup = nuApplication {
    name = "home-manager-backup";
    runtimeInputs = [pkgs.coreutils];
    file = ./home-manager-backup.nu;
  };
in {
  home-manager = {
    # Preserve every displaced file; repeated activations must not overwrite
    # a previous backup or delete unrelated files in the user's home.
    backupCommand = "${backup}/bin/home-manager-backup";

    useGlobalPkgs = true;
    useUserPackages = true;

    users.${username} = {
      imports = [
        (import (userRoot + "/home.nix"))
      ];
    };
    extraSpecialArgs = inputs // specialArgs;
  };

  # NixOS does not automatically source user profile.d files. The system
  # Fish login hook execs niri before ~/.config/fish/config.fish is read, so
  # seed the session here as well as Home Manager's native Fish integration.
  # Resolve the current user's profile, never another user's session values.
  environment.extraInit = ''
    if [ -n "''${USER:-}" ]; then
      hm_session_vars="/etc/profiles/per-user/$USER/etc/profile.d/hm-session-vars.sh"
      if [ -r "$hm_session_vars" ]; then
        . "$hm_session_vars"
      fi
      unset hm_session_vars
    fi
  '';
}
