# Linux-only command-line packages: nix-alien runs foreign Linux binaries, sysstat reads /proc, comma runs a program
# that is not installed.
{
  inputs,
  pkgs,
  system,
  ...
}:
{
  imports = [ inputs.nix-index-database.homeModules.nix-index ];

  home.packages = [
    inputs.nix-alien-source.packages.${system}.nix-alien
    pkgs.sysstat
  ];

  # comma (`, <program>`) looks the program up in the prebuilt nix-index database and runs it from nixpkgs. The
  # module wraps comma with the database, so nothing is indexed on this machine. It is Linux-only because the Mac
  # mini cannot fetch the database, a GitHub release asset, reliably.
  programs.nix-index-database.comma.enable = true;

  # The module also turns on programs.nix-index (nix-locate, the database in ~/.cache, and a command-not-found hook
  # for nushell that would replace the did_you_mean hook in modules/home/shell/nushell.nix). comma does not need
  # any of it, because its wrapper carries the database path.
  programs.nix-index.enable = false;
}
