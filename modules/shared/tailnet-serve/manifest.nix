# The manifest of declared entries and the program that applies it, built the same way on NixOS
# (modules/nixos/services/tailnet-serve.nix) and nix-darwin (modules/darwin/tailnet-serve.nix). The
# wrappers only decide how the program is started.
{
  lib,
  pkgs,
  cfg,
}:
{
  apply = pkgs.writeNuApplication {
    name = "tailnet-serve-apply";
    runtimeInputs = [ pkgs.coreutils ];
    file = ./apply.nu;
  };
  manifest = pkgs.writeText "tailnet-serve.json" (
    builtins.toJSON {
      inherit (cfg) rebuildAll;
      entries = lib.mapAttrsToList (
        name: entry: { inherit name; } // { inherit (entry) kind port target; }
      ) cfg.entries;
    }
  );
}
