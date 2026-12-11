# frp release binaries for the Mac mini (aarch64-darwin). nixpkgs builds frp from source and was one
# patch behind when this was written; frpc on the Mac needs the newest release, so this unpacks the
# official darwin/arm64 tarball (frpc, frps and their sample configs). update-pkgs lists frp under
# MANUAL: the package has no Linux build, so the Linux host that runs the checks cannot evaluate it.
{
  lib,
  stdenvNoCC,
  fetchurl,
}: let
  inherit (stdenvNoCC.hostPlatform) system;
in
  stdenvNoCC.mkDerivation (finalAttrs: {
    pname = "frp";
    version = "0.72.1";

    src = finalAttrs.passthru.sources.${system} or (throw "frp: unsupported system ${system}");

    strictDeps = true;
    dontConfigure = true;
    dontBuild = true;
    # The Mach-O binaries carry code signatures; stripping breaks them.
    dontStrip = true;

    installPhase = ''
      runHook preInstall
      install -Dm755 frpc $out/bin/frpc
      install -Dm755 frps $out/bin/frps
      runHook postInstall
    '';

    passthru.sources = {
      aarch64-darwin = fetchurl {
        url = "https://github.com/fatedier/frp/releases/download/v${finalAttrs.version}/frp_${finalAttrs.version}_darwin_arm64.tar.gz";
        hash = "sha256-BbBPGyOtp4wb1oP1EJFORjHocmo8BpoqsDJ2ALCupsw=";
      };
    };

    meta = {
      description = "Fast reverse proxy to expose a local server behind a NAT or firewall to the internet";
      homepage = "https://github.com/fatedier/frp";
      license = lib.licenses.asl20;
      mainProgram = "frpc";
      platforms = builtins.attrNames finalAttrs.passthru.sources;
      sourceProvenance = with lib.sourceTypes; [binaryNativeCode];
    };
  })
