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

}
