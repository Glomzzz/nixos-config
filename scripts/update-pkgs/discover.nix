# Lists the packages a target repository's overlay adds: one "name<TAB>position" line each, where position is the
# store path of the declaring file with its line. UPDATE_REPO names the repository; overlay.nix selects its overlay.
{
  repo ? builtins.getEnv "UPDATE_REPO",
}:
let
  flake = builtins.getFlake ("git+file://" + repo);
  overlay = import ./overlay.nix { inherit repo; };
  base = import flake.inputs.nixpkgs {
    system = "x86_64-linux";
    config.allowUnfree = true;
  };
  extended = base.extend overlay;
  added = builtins.attrNames (overlay extended base);
  line =
    name:
    let
      position = builtins.tryEval (extended.${name}.meta.position or "");
    in
    if position.success && position.value != "" then "${name}\t${position.value}" else null;
in
builtins.concatStringsSep "\n" (builtins.filter (x: x != null) (map line added))
