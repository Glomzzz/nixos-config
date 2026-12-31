# Google Antigravity CLI (`agy`), newer than nixpkgs' pkgs/by-name/an/antigravity-cli.
# The Google release manifest supplies the build ID and SHA-512 of each archive.
{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  versionCheckHook,
}:
let
  inherit (stdenv.hostPlatform) system isLinux isDarwin;
in
stdenv.mkDerivation (finalAttrs: {
  pname = "antigravity-cli";
  version = "1.6.7";
  buildId = "6098544143237120";

  src =
    finalAttrs.passthru.sources.${system} or (throw "antigravity-cli: unsupported system ${system}");

  strictDeps = true;
  __structuredAttrs = true;
  sourceRoot = ".";

  nativeBuildInputs = lib.optionals isLinux [ autoPatchelfHook ];
  buildInputs = lib.optionals isLinux [ stdenv.cc.cc.lib ];
  dontStrip = isDarwin;
  dontConfigure = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall
    install -Dm755 antigravity "$out/bin/agy"
    runHook postInstall
  '';

  nativeInstallCheckInputs = [ versionCheckHook ];
  doInstallCheck = true;

  passthru.sources =
    let
      base = "https://storage.googleapis.com/antigravity-public/antigravity-cli/${finalAttrs.version}-${finalAttrs.buildId}";
    in
    {
      x86_64-linux = fetchurl {
        url = "${base}/linux-x64/cli_linux_x64.tar.gz";
        hash = "sha512-LeIVUNjuv5iyHnxbu0MNrezj3GahrgIcqz/uqy/kK3b8Vyn0RvTXFY9kUiUDS3hGXcvbzaS3yrIFAHRN5Y+6aw==";
      };
      aarch64-darwin = fetchurl {
        url = "${base}/darwin-arm/cli_mac_arm64.tar.gz";
        hash = "sha512-CavKE1UBOybMenEb0FjFohMY5LoaLync71abs5AeV2CI87zcwwoNaA5DzkGarZ2zNtiSJlgriXkwxXDqaKdYUg==";
      };
    };

  meta = {
    description = "Google's Go-based terminal user interface (TUI) agent client";
    homepage = "https://antigravity.google";
    changelog = "https://antigravity.google/changelog";
    license = lib.licenses.unfree;
    platforms = builtins.attrNames finalAttrs.passthru.sources;
    mainProgram = "agy";
    sourceProvenance = with lib.sourceTypes; [ binaryNativeCode ];
  };
})
