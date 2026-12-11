# Evaluates one updated package for aarch64-darwin: its drvPath, or "unsupported" when its meta.platforms
# excludes macOS. This machine cannot build darwin packages, so an evaluation is all it can check.
{
  repo ? builtins.getEnv "UPDATE_REPO",
  pkg ? builtins.getEnv "UPDATE_PKG",
}: let
  pkgs = import ./default.nix {
    inherit repo;
    system = "aarch64-darwin";
  };
  p = pkgs.${pkg};
in
  if pkgs.lib.meta.availableOn pkgs.stdenv.hostPlatform p
  then p.drvPath
  else "unsupported"
