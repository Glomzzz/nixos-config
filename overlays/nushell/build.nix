# The nushell build for the whole system: nixpkgs' 0.117.0 with system-clipboard and the reedline patches from
# package.nix in this directory. Used by the NixOS overlay (so every pkgs.nushell wrapper gets this build) and by
# Home Manager.
{
  pkgs,
  inputs,
  system,
}:
  pkgs.callPackage ./package.nix {
    # Runs the checksum rewrite. The unpatched nixpkgs nushell: the overlaid pkgs.nushell would recurse.
    nuTool = inputs.nixpkgs.legacyPackages.${system}.nushell;
    nushell = inputs.nixpkgs.legacyPackages.${system}.nushell.override {
      additionalFeatures = features: features ++ ["system-clipboard"];
    };
  }
