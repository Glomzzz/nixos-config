{ pkgs, ... }: {
  # swaync (SwayNotificationCenter) replaces mako here. mako is a popup-only
  # daemon: once a notification times out it is gone, there is no history, no
  # unread count, and no do-not-disturb toggle. The KDE panel this config is
  # reproducing had all three (a notification centre with a persistent list, a
  # tray badge showing unread count, and a DND switch), so mako cannot reach
  # parity no matter how it is styled.
  #
  # swaync is still a native Wayland (wlr-layer-shell) daemon, still has a real
  # Home Manager module, and still registers org.freedesktop.Notifications - but
  # it adds the control centre, grouping, relative timestamps and DND that the
  # bar's custom/notification module drives via `swaync-client` (see the
  # `custom/notification` block in waybar.nix, which reads `swaync-client -swb`
  # for the unread count and toggles the panel and DND on click).
  #
  # Activation: the Home Manager module writes a `Type = "dbus"` user unit with
  # `BusName = org.freedesktop.Notifications`, bound to graphical-session.target.
  # That is the same bus name mako owned, and only one process can own it, which
  # is why the mako block is removed in the same change rather than disabled.
  services.swaync = {
    enable = true;
    package = pkgs.swaynotificationcenter;

    # -> $XDG_CONFIG_HOME/swaync/config.json
    #
    # Only behavioural/geometry keys live here. Every colour, border, radius,
    # font and padding mako expressed as a setting has no config.json
    # equivalent in swaync and is ported to style.css below.
    # config.json is a plain file, dotfiles/swaync/config.json, linked from the repo
    # in modules/home/dotfiles/default.nix. The notes above describe how the mako
    # settings were ported to it.

    # style.css is a plain file, dotfiles/swaync/style.css, linked from the repo
    # in modules/home/dotfiles/default.nix.
  };

  # notify-send, used by the QA scenarios and by scripts elsewhere in this
  # config. The swaync module already adds the daemon package and at-spi2-core.
  home.packages = [ pkgs.libnotify ];
}
