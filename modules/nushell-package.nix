# The nushell build for the whole system: nixos-unstable's 0.117.0 with system-clipboard and the
# reedline patches from pkgs/nushell.nix. The nixpkgs pin still has 0.116.1. Used by the NixOS
# overlay (so every pkgs.nushell wrapper gets this build) and by Home Manager.
{
  pkgs,
  inputs,
  system,
}:
  pkgs.callPackage ../pkgs/nushell.nix {
    # Runs the checksum rewrite. The unpatched nixpkgs nushell: the overlaid pkgs.nushell would recurse.
    nuTool = inputs.nixpkgs.legacyPackages.${system}.nushell;
    nushell = inputs.nixpkgs-nushell.legacyPackages.${system}.nushell.override {
      additionalFeatures = features: features ++ ["system-clipboard"];
    };
  }
