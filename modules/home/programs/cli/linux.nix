# Linux-only packages: nix-alien runs foreign Linux binaries, sysstat reads /proc, comma runs a program
# that is not installed, nix-locate finds which package ships a file.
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
    pkgs.antigravity-hub # The desktop client, separate from the cross-platform agy CLI.
    pkgs.sysstat
  ];

  # comma (`, <program>`) looks the program up in the prebuilt nix-index database and runs it from nixpkgs. The
  # module wraps comma with the database, so nothing is indexed on this machine. It is Linux-only because the Mac
  # mini cannot fetch the database, a GitHub release asset, reliably.
  programs.nix-index-database.comma.enable = true;

  # nix-locate, with the same database: the module wraps the package with the database path. Everything else the
  # module can do is off. The shell hooks stay out because the nushell one would replace the did_you_mean hook in
  # modules/home/shell/nushell.nix, and the symlink of the database into ~/.cache stays out because nothing reads it.
  programs.nix-index = {
    enable = true;
    enableBashIntegration = false;
    enableFishIntegration = false;
    enableZshIntegration = false;
    enableNushellIntegration = false;
    symlinkToCacheHome = false;
  };
}
