{
  lib,
  writeTextFile,
  nushell,
  coreutils,
  glibc,
  iproute2,
  libressl,
  tailscale,
}: let
  # The helper needs only lib and writeTextFile from pkgs.
  nuApplication = import ../../../modules/home/shell/nu-application.nix {
    pkgs = {inherit lib writeTextFile;};
    inherit nushell;
  };
in
  nuApplication {
    name = "ssh-proxy-mac-mini";
    runtimeInputs = [coreutils glibc.getent iproute2 libressl.nc tailscale];
    file = ./ssh-proxy-mac-mini.nu;
    # It needs glibc and iproute2.
    meta.platforms = lib.platforms.linux;
  }
