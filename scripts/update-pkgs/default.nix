# The target repository's nixpkgs with its overlay. UPDATE_SYSTEM selects the platform (default
# x86_64-linux); run.nu evaluates aarch64-darwin with it, since this machine cannot build for macOS.
{
  repo ? builtins.getEnv "UPDATE_REPO",
  system ?
    let
      s = builtins.getEnv "UPDATE_SYSTEM";
    in
    if s == "" then "x86_64-linux" else s,
}:
if repo == "" then
  throw "update-pkgs: UPDATE_REPO is not set"
else
  let
    flake = builtins.getFlake ("git+file://" + repo);
    base = import flake.inputs.nixpkgs {
      inherit system;
      config.allowUnfree = true;
    };
  in
  base.extend (import ./overlay.nix { inherit repo; })
