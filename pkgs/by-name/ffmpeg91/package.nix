# FFmpeg 9.1 on Linux: nixpkgs' own build with the 9.1 source tarball. The pinned nixpkgs carries
# 9.0.2. generic.nix takes the version and the source as arguments, which is how it asks to be
# overridden.
#
# Exposed as `ffmpeg91`, NOT as `ffmpeg`. Replacing `pkgs.ffmpeg` in the overlay would pull the new
# ABI through every consumer, and QtWebEngine, qtmultimedia and mpv rebuild for hours on that. The
# package lists that a person runs get 9.1 (modules/home/programs/cli/packages.nix and
# modules/home/programs/multimedia.nix); library users such as ffmpegthumbnailer keep nixpkgs' 9.0.2.
#
# On darwin this returns nixpkgs' ffmpeg unchanged. The Mac has no Apple Command Line Tools and
# nixpkgs' toolchain does not work there, so a source build is not possible; and packages such as
# ffmpegthumbnailer (in the shared Emacs package list) need ffmpeg's libraries, which the prebuilt
# binaries in ../ffmpeg-prebuilt/package.nix do not provide. The Mac's command-line ffmpeg is
# pkgs.ffmpeg-prebuilt, see modules/home/programs/cli/packages.nix.
{
  lib,
  stdenv,
  fetchurl,
  ffmpeg,
}:
if stdenv.hostPlatform.isDarwin then
  ffmpeg
else
  (ffmpeg.override {
    version = "9.1";
    source = fetchurl {
      url = "https://ffmpeg.org/releases/ffmpeg-9.1.tar.xz";
      hash = "sha256-Gk05SuY9GQpSbNBS60QVwVa1xeLfN++rQafeC4/eJDM=";
    };
  }).overrideAttrs
    (old: {
      # nixpkgs applies its openapv 1.1 compatibility patch to every ffmpeg >= 8 ("remove when >8.1.3
      # and >9.0.2"). 9.1 already carries the fix, so patch reports it as reversed and the build
      # stops; the remaining patches (nvccflags, the Chromium API) still apply.
      patches = builtins.filter (p: !(lib.hasInfix "openapv-1.1-compat" (toString p))) old.patches;

      # nixpkgs writes its configure flags for 9.0.2, and 9.1's configure rejects five of them
      # ("Unknown option --disable-opengl"): the OpenGL output device, CUDA and libnpp were dropped,
      # avutil is no longer a switch, and the old --enable-fontconfig flag went (nixpkgs already passes
      # --enable-libfontconfig, which is what 9.1 wants for drawtext). update-pkgs lists this package
      # under MANUAL, so check these spots on a version bump.
      configureFlags = builtins.filter (
        f:
        !(builtins.elem f [
          "--enable-avutil"
          "--disable-cuda"
          "--enable-fontconfig"
          "--disable-libnpp"
          "--disable-opengl"
        ])
      ) old.configureFlags;
    })
