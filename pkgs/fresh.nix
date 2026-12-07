{
  lib,
  rustPlatform,
  fetchFromGitHub,
  pkg-config,
  oniguruma,
}: let
  # Release v0.5.10, pinned by the commit that the tag points to.
  src = fetchFromGitHub {
    owner = "sinelaw";
    repo = "fresh";
    rev = "3cc71ddc77e861f0748f17d1532fb821aac6ea76";
    hash = "sha256-cCMOpCULqD/izAp0aDoopHOjVq3+czUy3bg9IrynelU=";
  };
in
  rustPlatform.buildRustPackage {
    pname = "fresh";
    version = "0.5.10";

    inherit src;
    cargoLock.lockFile = "${src}/Cargo.lock";

    # Build only the terminal editor crate; the other workspace members are not needed.
    cargoBuildFlags = ["--package" "fresh-editor"];

    # onig_sys links the system oniguruma (syntax highlighting regexes) through pkg-config.
    nativeBuildInputs = [pkg-config];
    buildInputs = [oniguruma];

    # The upstream test suite has not been run in the Nix sandbox yet.
    doCheck = false;

    meta = {
      description = "Terminal text editor with VS Code-style keys, no modes, and TypeScript plugins";
      homepage = "https://getfresh.dev";
      changelog = "https://github.com/sinelaw/fresh/releases/tag/v0.5.10";
      license = lib.licenses.gpl3Plus;
      mainProgram = "fresh";
      platforms = lib.platforms.unix;
    };
  }
