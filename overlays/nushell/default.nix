# Every pkgs.nushell wrapper (NixOS, pkgs/ and Home Manager) gets the interactive build
# (build.nix in this directory).
{
  inputs,
  system,
}: final: _prev: {
  nushell = import ./build.nix {
    pkgs = final;
    inherit inputs system;
  };
}
