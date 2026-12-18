# antigravity-cli: Google's Antigravity terminal agent client, installed as `agy`.
# Based on nixpkgs' pkgs/by-name/an/antigravity-cli/package.nix, pinned to the
# latest upstream release (1.5.27). Versions come from the `latest` pointer and
# the release manifest on storage.googleapis.com/antigravity-public/antigravity-cli.
{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  versionCheckHook,
}:
stdenv.mkDerivation (finalAttrs: {
  pname = "antigravity-cli";
  version = "1.5.27";
  buildId = "6126849739325440";

  # The tarball holds one ELF binary named `antigravity`. Its hash is the sha512
  # from the release manifest for the linux-x64 platform.
  src = fetchurl {
    url = "https://storage.googleapis.com/antigravity-public/antigravity-cli/${finalAttrs.version}-${finalAttrs.buildId}/linux-x64/cli_linux_x64.tar.gz";
    hash = "sha512-EOS2gcOI4CDVbyXgfBg41d7iojpXss02vDVMAqWNIStsvDsLfnE8is1pesHnQxervWCu67Y1GuIcOhWMfs74vg==";
  };

  strictDeps = true;
  sourceRoot = ".";

  nativeBuildInputs = [ autoPatchelfHook ];
  buildInputs = [ stdenv.cc.cc.lib ];

  dontConfigure = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall

    install -Dm755 antigravity "$out/bin/agy"

    runHook postInstall
  '';

  nativeInstallCheckInputs = [ versionCheckHook ];
  doInstallCheck = true;

  meta = {
    description = "Google's Go-based terminal user interface (TUI) agent client";
    homepage = "https://antigravity.google";
    changelog = "https://antigravity.google/changelog";
    license = lib.licenses.unfree;
    platforms = [ "x86_64-linux" ];
    mainProgram = "agy";
    sourceProvenance = with lib.sourceTypes; [ binaryNativeCode ];
  };
})
