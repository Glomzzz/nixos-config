{ lib, rustPlatform, systemd }:
rustPlatform.buildRustPackage {
  pname = "motion-remap";
  version = "0.1.0";

  src = lib.fileset.toSource {
    root = ../.;
    fileset = lib.fileset.unions [
      ./motion-remap/Cargo.toml
      ./motion-remap/Cargo.lock
      ./motion-remap/src
      ../dotfiles/motion/keys.json
      ../dotfiles/motion/remap.toml
    ];
  };

  cargoRoot = "pkgs/motion-remap";
  buildAndTestSubdir = "pkgs/motion-remap";
  cargoLock.lockFile = ./motion-remap/Cargo.lock;
  buildInputs = [systemd];
  buildFeatures = ["worker"];

  meta = {
    description = "Device-independent motion binding policy validator and engine";
    mainProgram = "motion-remap";
    platforms = lib.platforms.linux;
  };
}
