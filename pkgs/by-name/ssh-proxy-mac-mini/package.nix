{
  lib,
  writeNuApplication,
  coreutils,
  glibc,
  iproute2,
  libressl,
  tailscale,
}:
writeNuApplication {
  name = "ssh-proxy-mac-mini";
  runtimeInputs = [
    coreutils
    glibc.getent
    iproute2
    libressl.nc
    tailscale
  ];
  file = ./ssh-proxy-mac-mini.nu;
  # It needs glibc and iproute2.
  meta.platforms = lib.platforms.linux;
}
