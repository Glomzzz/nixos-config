# Home Manager modules shared by every host (NixOS and nix-darwin). The Linux-only modules are in
# ./linux.nix, which the NixOS layer adds (modules/nixos/core/home-manager.nix).
{username, ...}: {
  imports = [
    ./dotfiles
    ./programs
    ./shell
    ../services/home
  ];

  home.username = username;

  programs.home-manager.enable = true;
}
