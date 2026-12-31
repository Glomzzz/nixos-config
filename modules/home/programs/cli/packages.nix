{
  lib,
  pkgs,
  ...
}:
let
  sevenZip = import ./7zip.nix { inherit pkgs; };
  mkNuDerivation = import ../../../../lib/mk-nu-derivation.nix {
    inherit lib;
    nushell = pkgs.nushell;
    system = pkgs.stdenv.hostPlatform.system;
  };
  # just generates its nushell completions for the pinned version, so recipe names and parameters stay
  # in sync with the Justfile. nu_scripts' just module is not loaded: it would shadow this one.
  justCompletions = mkNuDerivation {
    name = "just-completions.nu";
    path = [ pkgs.just ];
    script = ''
      ^just --completions nushell | save --raw -f $env.out
    '';
  };
in
{
  programs.nushell.commandCompletions = {
    codex.nuScripts = "use";
    just.file = justCompletions;
    rg.nuScripts = "use";
    uv.nuScripts = "use";
    curl.nuScripts = "source";
  };

  home.packages = with pkgs; [
    age
    antigravity-cli
    codex
    just
    fastfetch
    zip
    unzip
    sevenZip
    ripgrep
    fd
    yazi
    mandible
    curl
    usbutils
    wget
    yq-go
    # Python tooling: uv manages interpreters, environments and scripts, ty is Astral's type checker and language server.
    uv
    ty
    # FFmpeg 9.1: nixpkgs' build with the 9.1 source on Linux (pkgs/by-name/ffmpeg91/package.nix, the ffmpeg91
    # attribute), the prebuilt release binaries on the Mac (pkgs/by-name/ffmpeg-prebuilt/package.nix). pkgs.ffmpeg
    # itself is untouched, so ffmpegthumbnailer and Qt keep the 9.0.2 libraries they were built for.
    (if stdenv.hostPlatform.isDarwin then ffmpeg-prebuilt else ffmpeg91)
  ];
}
