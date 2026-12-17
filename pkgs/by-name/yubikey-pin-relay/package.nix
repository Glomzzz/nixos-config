{
  lib,
  rustPlatform,
}:
rustPlatform.buildRustPackage {
  pname = "yubikey-pin-relay";
  version = "0.1.0";

  src = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.unions [
      ./Cargo.toml
      ./Cargo.lock
      ./src
    ];
  };

  cargoLock.lockFile = ./Cargo.lock;

  meta = {
    description = "Saved card PIN relay for gpg-agent, served by a user service";
    mainProgram = "yubikey-pin-relay";
    platforms = lib.platforms.linux;
  };
}
