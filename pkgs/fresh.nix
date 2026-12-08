{
  lib,
  rustPlatform,
  fetchFromGitHub,
  makeWrapper,
  pkg-config,
  oniguruma,
  scrollback-word-broker,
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
    nativeBuildInputs = [makeWrapper pkg-config];
    buildInputs = [oniguruma];

    # Run the editor under scrollback-word-broker. The broker keeps one cnws segmenter running and
    # sets MOTION_WORD_SOCKET for Chinese segmentation. The plugin also calls the same broker
    # binary to calculate Unicode word spans.
    postInstall = ''
      mkdir -p $out/libexec
      mv $out/bin/fresh $out/libexec/fresh
      makeWrapper ${lib.getExe scrollback-word-broker} $out/bin/fresh \
        --set FRESH_WORD_BROKER ${lib.getExe scrollback-word-broker} \
        --add-flags "run $out/libexec/fresh"
    '';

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
