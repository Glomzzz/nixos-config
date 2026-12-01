{
  config,
  lib,
  pkgs,
  ...
}: let
  helpers = import ./waybar/helpers.nix {inherit pkgs;};
in {
  programs.waybar = {
    enable = true;
    systemd = {
      enable = true;
      # niri.service binds to graphical-session.target.
      enableInspect = false;
    };
    settings.main = import ./waybar/settings.nix {
      inherit config lib pkgs helpers;
    };
    # style.css is a plain file, dotfiles/waybar/style.css, linked from the repo
    # in modules/home/dotfiles/default.nix.
  };
}
