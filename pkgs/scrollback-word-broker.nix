{ lib, rustPlatform, makeWrapper, chinese-word-segmentation }:
rustPlatform.buildRustPackage {
  pname = "scrollback-word-broker";
  version = "0.1.0";
  src = lib.fileset.toSource {
    root = ./scrollback-word-broker;
    fileset = lib.fileset.unions [
      ./scrollback-word-broker/Cargo.toml
      ./scrollback-word-broker/Cargo.lock
      ./scrollback-word-broker/src
    ];
  };
  cargoLock.lockFile = ./scrollback-word-broker/Cargo.lock;
  nativeBuildInputs = [makeWrapper];
  postInstall = ''
    wrapProgram "$out/bin/scrollback-word-broker" \
      --set MOTION_CNWS ${lib.getExe' chinese-word-segmentation "cnws-offsets"}
  '';
  meta = {
    description = "Per-viewer Chinese word segmentation broker";
    mainProgram = "scrollback-word-broker";
    platforms = lib.platforms.linux;
  };
}
