{
  lib,
  pkgs,
  ...
}:
let
  # Dev outputs whose .pc files Rust crates need: openssl, and the WebKitGTK 4.1 stack that
  # Tauri apps link (javascriptcoregtk-4.1 and webkit2gtk-4.1) with their Requires. Tauri on macOS uses
  # the system WebKit, so the WebKitGTK stack is Linux-only.
  # closePropagation adds the propagated dependencies, as a nixpkgs dev shell's pkg-config hook would.
  pkgConfigRoots = [
    pkgs.openssl.dev
  ]
  ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [
    pkgs.webkitgtk_4_1.dev
    pkgs.glib.dev
    pkgs.gtk3.dev
    pkgs.libsoup_3.dev
  ];
  pkgConfigDirs = lib.concatMap (p: [
    "${p}/lib/pkgconfig"
    "${p}/share/pkgconfig"
  ]) (lib.closePropagation pkgConfigRoots);
in
{
  # cargo is the rustup proxy.
  programs.nushell.commandCompletions = {
    cargo.nuScripts = "use";
    rustup.nuScripts = "use";
  };

  home.packages = with pkgs; [
    (lib.hiPrio rust-analyzer)
    rustup
    lldb
    # trunk is temporarily removed: nixpkgs' current build fails (zstd-sys cannot
    # find libzstd). Re-add it once nixpkgs fixes the build.
    cargo-generate
    wasm-pack
    openssl
    openssl.dev
  ];

  home.sessionVariables = {
    OPENSSL_DIR = "${pkgs.openssl.dev}";
    OPENSSL_LIB_DIR = "${pkgs.openssl.out}/lib";
    OPENSSL_INCLUDE_DIR = "${pkgs.openssl.dev}/include";
    PKG_CONFIG_PATH = lib.concatStringsSep ":" pkgConfigDirs;
  };
}
