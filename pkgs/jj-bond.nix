{
  lib,
  makeRustPlatform,
  rust-bin,
  fetchFromGitHub,
  nix-update-script,
}: let
  # Latest stable toolchain from rust-overlay. ratzgo (a dependency) uses
  # std::mem::DropGuard, which the rustc in nixpkgs does not yet ship as stable.
  toolchain = rust-bin.stable.latest.minimal;
  rustPlatform = makeRustPlatform {
    cargo = toolchain;
    rustc = toolchain;
  };
in
  rustPlatform.buildRustPackage (finalAttrs: {
    pname = "jj-bond";
    version = "0.1.11";

    src = fetchFromGitHub {
      owner = "TD-Sky";
      repo = "jj-bond";
      tag = "v${finalAttrs.version}";
      hash = "sha256-wzrI8WDWqF3Ij26mZMK0X+ef5I0uJfqyf8WQz+qh4rc=";
    };

    cargoLock.lockFile = "${finalAttrs.src}/Cargo.lock";

    # build.rs records the git revision with vergen-gix. The fetched source has no
    # .git directory, so ask vergen for idempotent output instead of reading one.
    env.VERGEN_IDEMPOTENT = "1";

    passthru.updateScript = nix-update-script {};

    meta = {
      description = "Jujutsu TUI";
      homepage = "https://github.com/TD-Sky/jj-bond";
      license = lib.licenses.mit;
      mainProgram = "jb";
    };
  })
