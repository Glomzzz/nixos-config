{pkgs, ...}: {
  # kitty's config is a plain file, dotfiles/kitty/kitty.conf, linked from the repo
  # in modules/home/dotfiles/default.nix. Nix only installs kitty and its fonts.
  home.packages = with pkgs; [
    kitty
    cascadia-code
    lxgw-wenkai
    noto-fonts-color-emoji
    nerd-fonts.symbols-only
  ];

  fonts.fontconfig.enable = true;
}
