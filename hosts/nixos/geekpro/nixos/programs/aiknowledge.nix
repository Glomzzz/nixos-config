# AI Knowledge desktop app (StepAI), installed on the GeekPro desktop only. The package is in
# the private shell-tools-nix flake input (pkgs/stepai/aiknowledge.nix there); its LAN ports are
# opened in hosts/nixos/geekpro/nixos/core/networking.nix.
{ pkgs, ... }: {
  environment.systemPackages = [ pkgs.aiknowledge ];
}
