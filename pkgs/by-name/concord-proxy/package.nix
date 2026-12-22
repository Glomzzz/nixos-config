# concord-proxy: the Concord proxy core (https://github.com/concord-net/concord). The package is not called concord
# because nixpkgs has an unrelated pkgs.concord, a C Discord library; the program is still bin/concord.
{
  lib,
  makeRustPlatform,
  rust-bin,
  callPackage,
  concord-tsnet,
  cmake,
  git,
  perl,
  pkg-config,
  rustPlatform,
}:
let
  # The workspace pins rustc 1.100.0 (rust-toolchain.toml); nixpkgs' rustc is older.
  toolchain = rust-bin.stable."1.100.0".minimal;
  concordRustPlatform = makeRustPlatform {
    cargo = toolchain;
    rustc = toolchain;
  };
in
concordRustPlatform.buildRustPackage (finalAttrs: {
  pname = "concord-proxy";
  # Release tag v0.1.1+3. Nix versions cannot carry "+", so the rebuild number follows a dot.
  version = "0.1.1.3";

  src = callPackage ./src.nix { };

  # Every patched dependency is vendored in the tree, so Cargo.lock has no git sources and the hash covers every crate.
  cargoHash = "sha256-tZ/OpqNh1pRK9Fpj8j4wU5p5qlOB1o1UHO0PJQj9+UE=";

  cargoBuildFlags = [
    "-p"
    "concord-desktop"
  ];

  # BoringSSL and aws-lc build from source (cmake, perl; boring-sys runs git init on its copy); bindgen needs libclang.
  nativeBuildInputs = [
    cmake
    git
    perl
    pkg-config
    rustPlatform.bindgenHook
  ];
  dontUseCmakeConfigure = true;

  # cargo-setup-hook points aws-lc-sys at a system AWS-LC, which nixpkgs does not provide; build the vendored copy.
  preBuild = ''
    unset AWS_LC_SYS_USE_SYSTEM
  '';

  # crates/tsnet/build.rs skips the Tailscale library without a Go toolchain, which is how it is
  # built here. The library comes from concord-tsnet and goes beside the executable, the first
  # place the core looks for it; no profile loads it unless mesh.tailscale is enabled.
  postInstall = ''
    install -m755 ${concord-tsnet}/lib/* $out/bin/
  '';

  # The workspace tests need network access and host privileges.
  doCheck = false;

  meta = {
    description = "Clash-compatible proxy core written in Rust";
    homepage = "https://github.com/concord-net/concord";
    license = lib.licenses.gpl3Plus;
    mainProgram = "concord";
    platforms = [
      "x86_64-linux"
      "aarch64-linux"
      "aarch64-darwin"
      "x86_64-darwin"
    ];
  };
})
