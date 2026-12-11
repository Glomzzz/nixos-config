{
  lib,
  pkgs,
  ...
}: {
  # kitty's config is a plain file, dotfiles/kitty/kitty.conf, linked from the repo
  # in modules/home/dotfiles/default.nix. Also install the optional word helper
  # for the Nushell scrollback overlay and pi.
  # The broker is Linux-only for now: it uses prctl(PR_SET_PDEATHSIG).
  home.packages = with pkgs;
    [
      kitty
      chinese-word-segmentation
    ]
    ++ lib.optional stdenv.hostPlatform.isLinux scrollback-word-broker
    ++ [
      cascadia-code
      lxgw-wenkai
      noto-fonts-color-emoji
      nerd-fonts.symbols-only
    ];

  fonts.fontconfig.enable = true;
}
