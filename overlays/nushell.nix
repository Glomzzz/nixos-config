# Every pkgs.nushell wrapper (NixOS, pkgs/ and Home Manager) gets the interactive build
# (modules/nushell-package.nix).
{
  inputs,
  system,
}: final: _prev: {
  nushell = import ../modules/nushell-package.nix {
    pkgs = final;
    inherit inputs system;
  };
}
