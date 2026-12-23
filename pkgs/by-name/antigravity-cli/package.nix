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
  version = "1.6.3";
  buildId = "6235377506320384";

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
        hash = "sha512-jHuKRt2By2bRvq4HcFaUlZymRkYZPi/lVmn9dU12H5OHd0W5H+aLoidNa/TSrxKtnQLr83cb33W3xhCj8gEm5w==";
      };
      aarch64-darwin = fetchurl {
        url = "${base}/darwin-arm/cli_mac_arm64.tar.gz";
        hash = "sha512-2gJW6d8OxdSESTVAsvMT082hWfMeZZuLWXde6MQDaHDUNgvLwHoOiiudzwsCf4wMSXovIFiuFagzOn/X7kEy1g==";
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
