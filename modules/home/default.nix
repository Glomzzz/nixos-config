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

  # Sets XDG_BIN_HOME, XDG_CACHE_HOME, XDG_CONFIG_HOME, XDG_DATA_HOME and XDG_STATE_HOME in the
  # session environment. Linux also gets them from modules/home/desktop/xdg.nix, which adds the
  # desktop parts; on the Mac this is the only source, and tools that honour XDG use ~/.cache and
  # ~/.config instead of ~/Library as the Linux side does. bun is one: without XDG_CACHE_HOME it
  # installs globals in ~/.bun/bin, which is not in home.sessionPath (~/.cache/.bun/bin is).
  xdg.enable = true;
}
