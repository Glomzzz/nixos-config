# Cloudflare One Client (WARP), the latest GA release from Cloudflare's own apt repository. nixpkgs lags it;
# this replaces pkgs.cloudflare-warp through the overlay, so services.cloudflare-warp uses it too.
# Version source: https://pkg.cloudflareclient.com/dists/noble/main/binary-amd64/Packages
# (scripts/update-pkgs/run.nu reads it and hands the version to nix-update).
{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  versionCheckHook,
  desktop-file-utils,
  dbus,
  dpkg,
  gtk3,
  libayatana-appindicator,
  libpcap,
  makeWrapper,
  nftables,
  nss,
  openssl,
  tpm2-tss,
  webkitgtk_4_1,
}:
stdenv.mkDerivation (finalAttrs: {
  pname = "cloudflare-warp";
  version = "2026.9.3927.0";

  src = fetchurl {
    name = "cloudflare-warp_${finalAttrs.version}_amd64.deb";
    url = "https://downloads.cloudflareclient.com/v1/download/noble-intel/version/${finalAttrs.version}";
    hash = "sha256-G9Hb0wtbWboX3VEjQO5KJJ1Oo3BJHvsbIl2rQ7Ew/2M=";
  };

  nativeBuildInputs = [
    makeWrapper
    dpkg
    autoPatchelfHook
    versionCheckHook
    desktop-file-utils
  ];

  buildInputs = [
    dbus
    libpcap
    openssl
    nss
    tpm2-tss
    (lib.getLib stdenv.cc.cc)
    gtk3
    libayatana-appindicator
    webkitgtk_4_1
  ];

  autoPatchelfIgnoreMissingDeps = [
    "libjvm.so"
    "libpcap.so.0.8"
  ];

  installPhase = ''
    runHook preInstall

    mv usr $out
    mv bin $out
    mv etc $out
    patchelf --replace-needed libpcap.so.0.8 ${libpcap}/lib/libpcap.so $out/bin/warp-dex
    mv lib/systemd/system $out/lib/systemd/
    substituteInPlace $out/lib/systemd/system/warp-svc.service \
      --replace-fail "ExecStart=" "ExecStart=$out"
    substituteInPlace $out/share/applications/com.cloudflare.WarpTaskbar.desktop \
                      $out/share/applications/com.cloudflare.warp.desktop \
      --replace-fail "Exec=" "Exec=$out"
    substituteInPlace $out/lib/systemd/user/warp-taskbar.service \
      --replace-fail "ExecStart=" "ExecStart=$out" \
      --replace-fail "BindsTo=" "PartOf="

    cat >>$out/lib/systemd/user/warp-taskbar.service <<EOF

    [Service]
    BindReadOnlyPaths=$out:/usr:
    EOF

    runHook postInstall
  '';

  postInstall = ''
    wrapProgram $out/bin/warp-svc --prefix PATH : ${lib.makeBinPath [ nftables ]}
    wrapProgram $out/bin/warp-cli --prefix PATH : ${lib.makeBinPath [ desktop-file-utils ]}
    wrapProgram $out/bin/warp-taskbar --prefix LD_LIBRARY_PATH : $out/lib/warp/lib
  '';

  doInstallCheck = true;

  meta = {
    description = "Cloudflare One Client (WARP): routes device traffic through Cloudflare";
    homepage = "https://pkg.cloudflareclient.com/";
    changelog = "https://github.com/cloudflare/cloudflare-docs/blob/production/src/content/warp-releases/linux/ga/${finalAttrs.version}.yaml";
    license = lib.licenses.unfree;
    mainProgram = "warp-cli";
    platforms = [ "x86_64-linux" ];
    sourceProvenance = with lib.sourceTypes; [ binaryNativeCode ];
  };
})
