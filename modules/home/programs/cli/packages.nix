{
  lib,
  pkgs,
  inputs,
  system,
  ...
}: let
  nix-alien = inputs.nix-alien-source.packages.${system}.nix-alien;
  sevenZip = import ./7zip.nix {inherit pkgs;};
  mkNuDerivation = import ../../../../lib/mk-nu-derivation.nix {
    inherit lib;
    nushell = pkgs.nushell;
    system = pkgs.stdenv.hostPlatform.system;
  };
  # just generates its nushell completions for the pinned version, so recipe names and parameters stay
  # in sync with the Justfile. nu_scripts' just module is not loaded: it would shadow this one.
  justCompletions = mkNuDerivation {
    name = "just-completions.nu";
    path = [pkgs.just];
    script = ''
      ^just --completions nushell | save --raw -f $env.out
    '';
  };
in {
  programs.nushell.commandCompletions = {
    just.file = justCompletions;
    rg.nuScripts = "use";
    curl.nuScripts = "source";
  };

  home.packages = with pkgs; [
    age
    just
    fastfetch
    zip
    unzip
    sevenZip
    ripgrep
    fd
    mandible
    nix-alien
    curl
    sysstat
    usbutils
    wget
    yq-go
  ];
}
