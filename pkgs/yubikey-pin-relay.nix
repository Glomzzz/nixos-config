{
  lib,
  rustPlatform,
}:
rustPlatform.buildRustPackage {
  pname = "yubikey-pin-relay";
  version = "0.1.0";

  src = lib.fileset.toSource {
    root = ./yubikey-pin-relay;
    fileset = lib.fileset.unions [
      ./yubikey-pin-relay/Cargo.toml
      ./yubikey-pin-relay/Cargo.lock
      ./yubikey-pin-relay/src
    ];
  };

  cargoLock.lockFile = ./yubikey-pin-relay/Cargo.lock;

  meta = {
    description = "Saved card PIN relay for gpg-agent, served by a user service";
    mainProgram = "yubikey-pin-relay";
    platforms = lib.platforms.linux;
  };
}
