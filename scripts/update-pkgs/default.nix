{repo ? builtins.getEnv "UPDATE_REPO"}:
if repo == ""
then throw "update-pkgs: UPDATE_REPO is not set"
else let
  flake = builtins.getFlake ("git+file://" + repo);
  base = import flake.inputs.nixpkgs {
    system = "x86_64-linux";
    config.allowUnfree = true;
  };
in
  base.extend (import ./overlay.nix {inherit repo;})
