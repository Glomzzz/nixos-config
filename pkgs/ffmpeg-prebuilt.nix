# FFmpeg 9.1 release binaries for the Mac mini (aarch64-darwin), from Martin Riedl's build server:
# static arm64 Mach-O builds of ffmpeg and ffprobe, one file per zip. The Mac cannot build FFmpeg
# from source (no Apple Command Line Tools, and nixpkgs' toolchain does not work there), and
# evermeet.cx does not provide native Apple Silicon builds.
#
# The download path carries the build id, so a version bump needs a new id and new hashes.
# update-pkgs lists this package under MANUAL: it has no Linux build, so the Linux host that runs
# the checks cannot evaluate it.
{
  lib,
  stdenvNoCC,
  fetchurl,
  unzip,
}: let
  inherit (stdenvNoCC.hostPlatform) system;
  version = "9.1";
  build = "1795207104";
  base = "https://ffmpeg.martin-riedl.de/download/macos/arm64/${build}_${version}";
in
  stdenvNoCC.mkDerivation (finalAttrs: {
    pname = "ffmpeg-prebuilt";
    inherit version;

    srcs =
      if system == "aarch64-darwin"
      then [
        (fetchurl {
          url = "${base}/ffmpeg.zip";
          hash = "sha256-H2bpppCn8cnmCwEjefiGnBGBjReX9Fsh27LyVkumGuE=";
        })
        (fetchurl {
          url = "${base}/ffprobe.zip";
          hash = "sha256-bvLfX1dQQpI6KFN6s3rfk28ovz57hd4joUR+1EfsHb0=";
        })
      ]
      else throw "ffmpeg-prebuilt: unsupported system ${system}";

    sourceRoot = ".";
    nativeBuildInputs = [unzip];

    strictDeps = true;
    dontConfigure = true;
    dontBuild = true;
    # The Mach-O binaries carry code signatures; stripping breaks them.
    dontStrip = true;

    installPhase = ''
      runHook preInstall
      install -Dm755 ffmpeg $out/bin/ffmpeg
      install -Dm755 ffprobe $out/bin/ffprobe
      runHook postInstall
    '';

    meta = {
      description = "FFmpeg and ffprobe release binaries for macOS arm64";
      homepage = "https://ffmpeg.martin-riedl.de";
      # The builds are configured with --enable-gpl.
      license = lib.licenses.gpl3Plus;
      mainProgram = "ffmpeg";
      platforms = ["aarch64-darwin"];
      sourceProvenance = with lib.sourceTypes; [binaryNativeCode];
    };
  })
