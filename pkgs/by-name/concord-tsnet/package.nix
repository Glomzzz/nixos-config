{
  lib,
  stdenv,
  buildGoModule,
  callPackage,
}:
# Concord's Tailscale node (crates/tsnet/go), a Go c-shared library that the core loads only when
# mesh.tailscale runs. The upstream build script (crates/tsnet/build.rs) refuses any Go other than
# the exact one named in go.mod and fetches modules at build time, so it is built here instead,
# the same way it does it: same tags and flags, modules from the vendored tree and a fixed hash.
buildGoModule (finalAttrs: {
  pname = "concord-tsnet";
  version = "0.1.0.3";

  src = callPackage ../concord-proxy/src.nix { };
  modRoot = "crates/tsnet/go";
  # The module replaces github.com/metacubex/tailscale with vendor/tailscale in the same tree.
  vendorHash = "sha256-2W893GAgI+5rIuS+hetBhY9vzkMVoRgl67eAbywpE00=";

  subPackages = [ "." ];
  doCheck = false;

  buildPhase = ''
    runHook preBuild
    go build -buildmode=c-shared -trimpath -buildvcs=false \
      -tags "$(tr '\n' ' ' < omit-tags.txt)" \
      -ldflags "-s -w -buildid=" \
      -o libconcord_tsnet${stdenv.hostPlatform.extensions.sharedLibrary} .
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -Dm755 libconcord_tsnet${stdenv.hostPlatform.extensions.sharedLibrary} -t $out/lib
    runHook postInstall
  '';

  meta = {
    description = "Tailscale node library loaded by Concord for mesh.tailscale";
    homepage = "https://github.com/concord-net/concord";
    license = lib.licenses.gpl3Plus;
    platforms = [
      "x86_64-linux"
      "aarch64-linux"
      "aarch64-darwin"
      "x86_64-darwin"
    ];
  };
})
