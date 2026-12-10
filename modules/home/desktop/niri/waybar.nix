{
  config,
  pkgs,
  ...
}: let
  helpers = import ./waybar/helpers.nix {
    inherit pkgs;
    nushell = config.programs.nushell.package;
  };
in {
  # The bar's config is dotfiles/waybar/config and its style is dotfiles/waybar/style.css,
  # both linked from the repo in modules/home/dotfiles/default.nix. The config calls
  # these helper scripts by name, so Nix only installs them.
  home.packages = [
    helpers.setProfile
    helpers.idleInhibit
    helpers.weatherScript
    helpers.netspeed
    helpers.keydLayer
  ];

  programs.waybar = {
    enable = true;
    systemd = {
      enable = true;
      # niri.service binds to graphical-session.target.
      enableInspect = false;
    };
  };
}
