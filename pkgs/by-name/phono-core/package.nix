# On-device Pinyin inference runtime and C ABI SDK for Phono; not in nixpkgs.
# Pinned to the release SDK listed in phono-fcitx5-addon's ci/core-sdk.json.
{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  nix-update-script,
}:
stdenv.mkDerivation (finalAttrs: {
  pname = "phono-core";
  version = "0.2.0";

  # Use the release SDK pinned by phono-fcitx5-addon's ci/core-sdk.json.
  # It contains the self-contained ExecuTorch runtime and dependency notices.
  src = fetchurl {
    url = "https://github.com/phono-project/phono-core/releases/download/v${finalAttrs.version}/phono-core-sdk-${finalAttrs.version}-linux-x86_64.tar.gz";
    hash = "sha256-3remX5yCwmtLAcCph1pKxfF58rd4thwJ7dgacItnYpg=";
  };

  sourceRoot = ".";
  strictDeps = true;
  __structuredAttrs = true;
  nativeBuildInputs = [ autoPatchelfHook ];
  buildInputs = [ stdenv.cc.cc.lib ];
  dontConfigure = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall
    mkdir -p "$out"
    cp -r include lib share "$out/"
    runHook postInstall
  '';

  passthru.updateScript = nix-update-script { };

  meta = {
    description = "On-device Pinyin inference runtime and C ABI SDK for Phono";
    homepage = "https://github.com/phono-project/phono-core";
    changelog = "https://github.com/phono-project/phono-core/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.apache20;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
  };
})
