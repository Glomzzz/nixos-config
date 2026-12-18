# StepAI GCC 11 owns the gcc, g++, and c++ names on the GeekPro desktop only
# (docs/stepai.md). hiPrio beats both the shared GCC 16 and clang; the shared cpp.nix leaves cc
# to clang.
{
  lib,
  pkgs,
  ...
}:
{
  home.packages = [ (lib.hiPrio pkgs.stepai-gcc11) ];
}
