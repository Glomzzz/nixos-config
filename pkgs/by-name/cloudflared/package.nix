# cloudflared, newer than nixpkgs: the Cloudflare Tunnel connector, also the client for `cloudflared access`.
# Based on nixpkgs' pkgs/by-name/cl/cloudflared/package.nix, without its passthru tests. The overlay in
# pkgs/default.nix makes this pkgs.cloudflared on NixOS and the Mac mini. update-pkgs bumps version and both hashes.
{
  lib,
  stdenv,
  buildGoModule,
  fetchFromGitHub,
  writableTmpDirAsHomeHook,
}:
buildGoModule (finalAttrs: {
  pname = "cloudflared";
  version = "2026.12.1";

  src = fetchFromGitHub {
    owner = "cloudflare";
    repo = "cloudflared";
    tag = finalAttrs.version;
    hash = "sha256-TWTKb3hoUYVq98/abIlWfZl58ALByAYJ7hFWPjzI2N0=";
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
