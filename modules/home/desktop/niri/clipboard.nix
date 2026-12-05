{
  config,
  pkgs,
  ...
}: let
  nuApplication = import ../../shell/nu-application.nix {
    inherit pkgs;
    nushell = config.programs.nushell.package;
  };
in {
  # Plasma's clipboard applet kept history for us; cliphist does that here. The
  # module runs two wl-paste watchers (text and images) against a small store.
  services.cliphist = {
    enable = true;
    allowImages = true;
  };

  # Keeps the Wayland clipboard after the program that copied it exits. nushell
  # copies from an in-process thread (arboard -> wl-clipboard-rs), so without this
  # the selection vanishes when nushell exits. Regular clipboard only: PRIMARY is
  # left alone, as with clipferry. Measured: copies from nushell, WeChat, QQ and
  # Firefox survive a normal exit with this running, and are lost without it.
  services.wl-clip-persist = {
    enable = true;
    clipboardType = "regular";
  };

  # QQ and WeChat mix native Wayland windows with X11 clipboard access. The
  # satellite's wl_data_device bridge only sees offers while an X11 surface
  # has focus, so pasting into those native windows can read a stale selection.
  # clipferry watches data-control/XFIXES instead, preserving all MIME types
  # and backstopping the satellite without polling or ownership feedback loops.
  systemd.user.services.clipferry = {
    Unit = {
      Description = "X11 and Wayland clipboard bridge";
      After = [config.wayland.systemd.target];
      PartOf = [config.wayland.systemd.target];
      StartLimitIntervalSec = 0;
    };
    Service = {
      ExecStart = "${pkgs.clipferry}/bin/clipferry --skip-sensitive";
      Restart = "always";
      RestartSec = 1;
      RestartSteps = 5;
      RestartMaxDelaySec = 30;
      NoNewPrivileges = true;
      ProtectSystem = "strict";
      ProtectHome = "read-only";
      RestrictAddressFamilies = ["AF_UNIX"];
      # Keep /tmp/.X11-unix visible; the bridge needs the satellite's socket.
      # clipferry also applies its own Landlock sandbox after connecting.
    };
    Install.WantedBy = [config.wayland.systemd.target];
  };

  # cliphist itself has no picker UI, so pair it with fuzzel in dmenu mode.
  # Bound in dotfiles/niri/config.kdl via this script rather than a long inline command.
  home.packages = [
    pkgs.clipferry
    (nuApplication {
      name = "clipboard-history";
      runtimeInputs = [pkgs.cliphist pkgs.fuzzel pkgs.wl-clipboard];
      file = ./scripts/clipboard-history.nu;
    })
  ];
}
