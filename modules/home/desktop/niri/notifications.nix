{pkgs, ...}: {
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
    settings = {
      # mako: anchor = "top-right", layer = "overlay".
      positionX = "right";
      positionY = "top";
      layer = "overlay";
      layer-shell = true;
      control-center-layer = "top";

      # Let style.css win over the ambient GTK theme, the way mako's own
      # settings did (mako never consulted GTK at all).
      ignore-gtk-theme = true;
      cssPriority = "user";

      # mako: margin = "12". swaync has no popup margin key; the control centre
      # has its own, so the 12px gap is applied there and to the popup via the
      # `.notification-background` padding in style.css.
      control-center-margin-top = 12;
      control-center-margin-bottom = 12;
      control-center-margin-right = 12;
      control-center-margin-left = 12;

      # mako: width = 380.
      notification-window-width = 380;
      # mako's `height = 160` was a per-notification MAXIMUM. swaync's
      # equivalent key sizes the whole popup stack, so clamping it to 160 would
      # truncate the second and later notifications. -1 = fit to content, which
      # is the faithful port of "as tall as it needs to be, up to a limit".
      notification-window-height = -1;

      # TIMEOUTS ARE SECONDS HERE, MILLISECONDS IN MAKO.
      # mako default-timeout 6000 ms -> 6 s
      # mako "urgency=low"  timeout 4000 ms -> 4 s
      # mako "urgency=critical" timeout 0 -> 0, which means "never auto-dismiss"
      # in both tools, so that one value carries across unchanged.
      timeout = 6;
      timeout-low = 4;
      timeout-critical = 0;

      # mako: icons = true. `max-icon-size = 48` is NOT set here - swaync's
      # `notification-icon-size` key is deprecated in its own schema; the size
      # is the `--notification-icon-size` CSS variable in style.css instead.
      image-visibility = "when-available";

      # mako: actions = true. mako: markup = true has no key because swaync
      # always renders Pango markup in the body.
      notification-2fa-action = true;
      notification-inline-replies = false;

      # mako: ignore-timeout = false, i.e. an application's requested timeout is
      # honoured. swaync has no inverse switch; it honours the hint by default.

      # Control centre - the part mako had no equivalent for at all.
      control-center-width = 420;
      control-center-height = 600;
      fit-to-screen = true;
      notification-grouping = true;
      relative-timestamps = true;
      keyboard-shortcuts = true;
      hide-on-clear = false;
      hide-on-action = true;
      transition-time = 200;
      text-empty = "No Notifications";
      widgets = ["title" "dnd" "notifications"];
      widget-config = {
        title = {
          text = "Notifications";
          clear-all-button = true;
          button-text = "Clear All";
        };
        dnd = {
          text = "Do Not Disturb";
        };
        notifications = {
          vexpand = true;
        };
      };
    };

    # style.css is a plain file, dotfiles/swaync/style.css, linked from the repo
    # in modules/home/dotfiles/default.nix.
  };

  # notify-send, used by the QA scenarios and by scripts elsewhere in this
  # config. The swaync module already adds the daemon package and at-spi2-core.
  home.packages = [pkgs.libnotify];
}
