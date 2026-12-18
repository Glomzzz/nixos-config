# pkgs.writeNuApplication, built with the nushell of the same package set: the interactive build on the hosts
# (overlays/default.nix, hosts), nixpkgs' own where only overlays.default is applied. See lib/write-nu-application.nix.
final: _prev: {
  writeNuApplication = final.callPackage ../lib/write-nu-application.nix { };
}
