# The manifest of declared entries and the program that applies it, built the same way on NixOS
# (modules/services/nixos/tailnet-serve.nix) and nix-darwin (hosts/darwin/macmini/tailnet-serve.nix). The
# wrappers only decide how the program is started.
{
  lib,
  pkgs,
  cfg,
}: let
  nuApplication = import ../../home/shell/nu-application.nix {
    inherit pkgs;
    nushell = pkgs.nushell;
  };
in {
  apply = nuApplication {
    name = "tailnet-serve-apply";
    runtimeInputs = [pkgs.coreutils];
    file = ./apply.nu;
  };
  manifest = pkgs.writeText "tailnet-serve.json" (builtins.toJSON {
    inherit (cfg) rebuildAll;
    entries = lib.mapAttrsToList (name: entry: {inherit name;} // {inherit (entry) kind port target;}) cfg.entries;
  });
}
