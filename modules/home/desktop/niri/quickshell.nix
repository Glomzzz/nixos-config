{
  config,
  lib,
  pkgs,
  ...
}:
let
  helpers = import ./quickshell/helpers.nix {
    inherit pkgs;
  };

  # Crop out the bottom "Artist Interpretation" caption (row 1090+) identically to
  # modules/nixos/desktop/session.nix so the lock screen matches the SDDM greeter.
  lockWallpaper =
    pkgs.runCommand "quickshell-lock-wallpaper.jpg" { nativeBuildInputs = [ pkgs.imagemagick ]; }
      ''
        magick ${../../../../assets/e022.jpg} -crop 2000x1085+0+0 +repage -quality 95 $out
      '';

  servicePath = lib.concatStringsSep ":" [
    (lib.makeBinPath [
      pkgs.niri
      pkgs.wireplumber
      pkgs.brightnessctl
      pkgs.asusctl
      pkgs.playerctl
      pkgs.cliphist
      pkgs.wl-clipboard
      pkgs.networkmanagerapplet
      pkgs.networkmanager
      pkgs.blueman
      pkgs.pwvucontrol
      pkgs.systemd
      pkgs.coreutils
      pkgs.procps
      pkgs.gnugrep
      pkgs.keyd
      pkgs.quickshell
    ])
    "/etc/profiles/per-user/${config.home.username}/bin"
    "/run/current-system/sw/bin"
  ];
in
{
  # The QML configuration lives in dotfiles/quickshell/ and is linked from the
  # repo by modules/home/dotfiles/linux.nix. Keep Quickshell, libnotify (which
  # keeps `notify-send` for scripts and alerts now that swaync is gone), and
  # the helpers in this Linux-only module (never in shared cli/packages.nix)
  # so macOS evaluates.
  home.packages = [
    pkgs.quickshell
    pkgs.libnotify
    helpers.setProfile
    helpers.idleInhibit
    helpers.weatherScript
    helpers.netspeed
    helpers.keydLayer
  ];

  xdg.dataFile."quickshell/lock-wallpaper.jpg".source = lockWallpaper;

  systemd.user.services.quickshell = {
    Unit = {
      Description = "Quickshell desktop shell";
      After = [ "graphical-session.target" ];
      PartOf = [ "graphical-session.target" ];
      ConditionEnvironment = "WAYLAND_DISPLAY";
    };
    Service = {
      ExecStart = "${pkgs.quickshell}/bin/quickshell -p ${config.xdg.configHome}/quickshell/shell.qml";
      Restart = "on-failure";
      RestartSec = 2;
      Environment = [
        "PATH=${servicePath}"
        "QSG_RENDER_LOOP=threaded"
      ];
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };
}
