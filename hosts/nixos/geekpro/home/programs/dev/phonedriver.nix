# Phone and emulator control for AI agents, installed on the GeekPro desktop only.
# adb comes from the shared Android module.
{ pkgs, ... }: {
  home.packages = [ pkgs.phonedriver ];
}
