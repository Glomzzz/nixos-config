# The overlay for the packages this repository defines. Every directory under by-name/ that holds a package.nix is one
# package: its name is the directory name and it is built with callPackage and no arguments, so nothing is registered by
# hand. variants.nix covers the few files that need arguments.
#
# Not packages, so not here: the builds and overrides of nixpkgs packages are in overlays/ (nushell, yubikey-touch-detector).
# See docs/packaging.md.
final: prev: let
  # The names of the attributes cannot depend on `final`, so lib comes from the layer below.
  inherit (prev) lib;
  variants = import ./variants.nix;
  byName =
    lib.mapAttrs
    (name: _: final.callPackage (./by-name + "/${name}/package.nix") {})
    (lib.filterAttrs
      (name: type:
        type
        == "directory"
        && !(builtins.elem name variants.bases)
        && builtins.pathExists (./by-name + "/${name}/package.nix"))
      (builtins.readDir ./by-name));
in
  byName // variants.make final prev
