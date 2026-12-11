# Linux-only command-line packages: nix-alien runs foreign Linux binaries, sysstat reads /proc.
{
  inputs,
  pkgs,
  system,
  ...
}: {
  home.packages = [
    inputs.nix-alien-source.packages.${system}.nix-alien
    pkgs.sysstat
  ];
}
