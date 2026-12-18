{
  lib,
  pkgs,
  username,
  ...
}:
let
  mkNuDerivation = import ../../../lib/mk-nu-derivation.nix {
    inherit lib;
    nushell = pkgs.nushell;
    system = pkgs.stdenv.hostPlatform.system;
  };
  # niri generates its own nushell completions for the installed version; carapace and nu_scripts have no niri completer.
  niriCompletions = mkNuDerivation {
    name = "niri-completions.nu";
    path = [ pkgs.niri ];
    script = ''
      ^niri completions nushell | save --raw -f $env.out
    '';
  };
in
{
  # nixpkgs' `programs.niri` module installs niri with niri-session, its systemd user units, the Wayland session
  # entry and the portal config, and turns on polkit, gnome-keyring and dconf. The user-level config is
  # dotfiles/niri/config.kdl; modules/home/desktop/niri/host.nix generates its per-host include.
  programs.niri = {
    enable = true;
    package = pkgs.niri;
    # Nautilus is the module's default file chooser, and installing it adds a GNOME file manager. The portal config
    # below keeps the gtk file chooser, so it is not needed.
    useNautilus = false;
  };
  home-manager.users.${username}.programs.nushell.commandCompletions.niri.file = niriCompletions;

  # Register Blueman's system D-Bus service and privileged mechanism. Home
  # Manager owns its session applet; Waybar opens the device manager.
  services.blueman.enable = true;

  # X11 applications (Steam, Discord, JetBrains) talk to niri through
  # xwayland-satellite. niri spawns it on demand when it is on PATH.
  environment.systemPackages = [
    pkgs.xwayland-satellite
  ];

  # Screen sharing and file pickers need a portal implementation that is not
  # tied to a full desktop environment.
  xdg.portal = {
    enable = true;
    extraPortals = [ pkgs.xdg-desktop-portal-gtk ];
    config.niri = {
      default = [
        "gnome"
        "gtk"
      ];
      "org.freedesktop.impl.portal.Access" = [ "gtk" ];
      "org.freedesktop.impl.portal.FileChooser" = [ "gtk" ];
      "org.freedesktop.impl.portal.Notification" = [ "gtk" ];
      "org.freedesktop.impl.portal.Secret" = [ "gnome-keyring" ];
    };
  };
}
