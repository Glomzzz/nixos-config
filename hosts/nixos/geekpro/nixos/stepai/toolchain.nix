# StepAI toolchain on this desktop (docs/stepai.md): the zp package manager, the GCC 11 C++
# compiler, and the build-time tools that shell-tools declares as dependencies (doxygen,
# flawfinder). Other machines do not get them. The packages come from the shell-tools-nix flake
# input, which the geekpro host module applies as an overlay.
{ pkgs, ... }: {
  # Binaries installed by stepai-bootstrap (zp, zc, zx, zx-*, zd, ztc8, zod).
  environment.sessionVariables.PATH = [ "/opt/stepai/earth/cmd" ];

  environment.systemPackages = [
    pkgs.doxygen
    pkgs.flawfinder
    pkgs.stepai-bootstrap
    pkgs.stepai-gcc11
    pkgs.stepai-zp
  ];
}
