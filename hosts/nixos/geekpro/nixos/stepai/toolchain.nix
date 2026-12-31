# StepAI toolchain on this desktop (docs/stepai.md): the zp package manager, the GCC 11 C++
# compiler, and the build-time tools that shell-tools declares as dependencies (doxygen,
# flawfinder). Other machines do not get them. The packages come from the shell-tools-nix flake
# input, which the geekpro host module applies as an overlay.
{
  inputs,
  lib,
  pkgs,
  ...
}:
let
  # Deploying switches the system profile without rerunning bootstrap. Provide
  # exported zx subcommands as fallbacks until the next /opt installation.
  tools = inputs.shell-tools-nix.packages.${pkgs.stdenv.hostPlatform.system};
  zxCommands = lib.filterAttrs (name: _: lib.hasPrefix "zx-" name) tools;
in
{
  # Binaries installed by stepai-bootstrap (zp, zc, zx, zx-*, zd, ztc8, zod).
  environment.sessionVariables.PATH = [ "/opt/stepai/earth/cmd" ];

  environment.systemPackages = [
    pkgs.doxygen
    pkgs.flawfinder
    pkgs.stepai-bootstrap
    pkgs.stepai-gcc11
    pkgs.stepai-zp
  ]
  ++ builtins.attrValues zxCommands;
}
