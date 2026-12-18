# The overlays this repository's hosts apply (overlays/default.nix: local pkgs, the patched nushell, rust-overlay,
# the host-only overrides) and allowUnfree, the same on NixOS and on nix-darwin.
{
  inputs,
  system,
  ...
}:
{
  nixpkgs.overlays = (import ../../overlays { inherit inputs; }).hosts system;
  nixpkgs.config.allowUnfree = true;
}
