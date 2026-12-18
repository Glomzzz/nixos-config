# cloudflared, newer than nixpkgs: the Cloudflare Tunnel connector, also the client for `cloudflared access`.
# Based on nixpkgs' pkgs/by-name/cl/cloudflared/package.nix, without its passthru tests. The overlay in
# pkgs/default.nix makes this pkgs.cloudflared on NixOS and the Mac mini. update-pkgs bumps version and both hashes.
#
# Go: 2026.12.2 requires Go 1.27.5 (go.mod), which nixpkgs had only on staging when this was written. Until the locked
# nixpkgs has it, the build uses go_1_27 with nixpkgs' own change for that bump (the version and the source hash), so
# the toolchain is not in the binary cache and each host compiles it once. The override steps aside by itself once
# pkgs.go is 1.27.5 or newer; then delete the `go`, `go_1_27` and `fetchurl` arguments, the let block and the
# buildGoModule.override call.
{
  lib,
  stdenv,
  buildGoModule,
  go,
  go_1_27,
  fetchurl,
  fetchFromGitHub,
  writableTmpDirAsHomeHook,
}:
let
  needed = "1.27.5";
  goForBuild =
    if lib.versionAtLeast go.version needed then
      go
    else
      go_1_27.overrideAttrs (_: {
        version = needed;
        src = fetchurl {
          url = "https://go.dev/dl/go${needed}.src.tar.gz";
          hash = "sha256-cri6xmlmaxpycG8HA7q/iTbzFhg6/UzcR5rbKlmzR3k=";
        };
      });
in
(buildGoModule.override { go = goForBuild; }) (finalAttrs: {
  pname = "cloudflared";
  version = "2026.12.2";

  src = fetchFromGitHub {
    owner = "cloudflare";
    repo = "cloudflared";
    tag = finalAttrs.version;
    hash = "sha256-wupswtS0u24O02DHMFqgRUuPObNW1ZG3FKsM4WoE2bA=";
  };

  vendorHash = "sha256-EL2tO5TddKnezZKDU9xkIeQH0POcsC0rGgu7q5AriDs=";

  ldflags = [
    "-s"
    "-w"
    "-X main.Version=${finalAttrs.version}"
    # Turns off cloudflared's self-update: the version comes from this file.
    "-X github.com/cloudflare/cloudflared/cmd/cloudflared/updater.BuiltForPackageManager=nixpkgs"
  ];

  # sshgen_test.go writes to ~/.cloudflared.
  nativeCheckInputs = [ writableTmpDirAsHomeHook ];

  # Tests that need raw ICMP sockets, a ping group, or timing the sandbox does not give, as in nixpkgs.
  preCheck = ''
    substituteInPlace "ingress/origin_icmp_proxy_test.go" \
      --replace-warn "TestICMPRouterEcho" "SkipICMPRouterEcho" \
      --replace-warn "TestConcurrentRequestsToSameDst" "SkipConcurrentRequestsToSameDst" \
      --replace-warn "TestICMPRouterRejectNotEcho" "SkipICMPRouterRejectNotEcho" \
      --replace-warn "TestTraceICMPRouterEcho" "SkipTraceICMPRouterEcho"
    substituteInPlace "ingress/icmp_posix_test.go" \
      --replace-warn "TestFunnelIdleTimeout" "SkipFunnelIdleTimeout" \
      --replace-warn "TestReuseFunnel" "SkipReuseFunnel"
    substituteInPlace "datagramsession/manager_test.go" \
      --replace-warn "TestManagerCtxDoneCloseSessions" "SkipManagerCtxDoneCloseSessions"
    substituteInPlace "crypto/curves_test.go" \
      --replace-warn "TestSupportedCurvesNegotiation" "SkipSupportedCurvesNegotiation"
  '';

  doCheck = !stdenv.hostPlatform.isDarwin;

  meta = {
    description = "Client for various Cloudflare services, including Tunnel, Access, and DNS over HTTPS";
    homepage = "https://www.cloudflare.com/products/tunnel";
    changelog = "https://raw.githubusercontent.com/cloudflare/cloudflared/refs/tags/${finalAttrs.version}/RELEASE_NOTES";
    license = lib.licenses.asl20;
    platforms = lib.platforms.unix;
    mainProgram = "cloudflared";
  };
})
