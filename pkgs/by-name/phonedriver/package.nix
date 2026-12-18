# phonedriver: MCP server and CLI that lets an AI agent see and drive Android
# phones and emulators over adb. Not in nixpkgs. The npm launcher only downloads
# this same release binary at first run, so Nix pins the GitHub release tarball instead.
{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  makeWrapper,
  android-tools,
  nix-update-script,
}:
stdenv.mkDerivation (finalAttrs: {
  pname = "phonedriver";
  version = "0.2.0";

  # The tarball holds one ELF binary plus LICENSE, NOTICE, and the changelog.
  src = fetchurl {
    url = "https://github.com/hridaya423/phonedriver/releases/download/v${finalAttrs.version}/phonedriver-x86_64-unknown-linux-gnu.tar.gz";
    hash = "sha256-XTD9E367xeJ0BDV11Ex/O7IGlC4PWvwlhhUQFU0igSQ=";
  };

  strictDeps = true;
  nativeBuildInputs = [
    autoPatchelfHook
    makeWrapper
  ];
  buildInputs = [ stdenv.cc.cc.lib ];

  dontConfigure = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall

    install -Dm755 phonedriver "$out/bin/phonedriver"
    wrapProgram "$out/bin/phonedriver" \
      --suffix PATH : ${lib.makeBinPath [ android-tools ]}

    runHook postInstall
  '';

  passthru.updateScript = nix-update-script { };

  meta = {
    description = "MCP server and CLI that lets AI agents see and control Android and iOS phones and emulators";
    homepage = "https://phonedriver.dev";
    changelog = "https://github.com/hridaya423/phonedriver/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.agpl3Only;
    mainProgram = "phonedriver";
    platforms = [ "x86_64-linux" ];
    sourceProvenance = with lib.sourceTypes; [ binaryNativeCode ];
  };
})
