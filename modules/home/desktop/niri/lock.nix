{
  config,
  pkgs,
  ...
}: let
  # swaylock-effects is a drop-in fork that still installs its binary as
  # `swaylock`. Plain swaylock does NOT understand screenshots/effect-blur/
  # clock/indicator, so those settings below require this package.
  swaylockPackage = pkgs.swaylock-effects;
  nuApplication = import ../../shell/nu-application.nix {
    inherit pkgs;
    nushell = pkgs.nushell;
  };
  # The one entry point for locking: swayidle, Mod+Escape and the lid switch all use it.
  lockScreen = nuApplication {
    name = "lock-screen";
    file = ./lock-screen.nu;
    runtimeInputs = [pkgs.coreutils];
    substitutions = {
      "@swaylock@" = "${config.programs.swaylock.package}/bin/swaylock";
      "@relay@" = "${pkgs.yubikey-pin-relay}/bin/yubikey-pin-relay";
      "@systemctl@" = "${pkgs.systemd}/bin/systemctl";
    };
  };
in {
  # swaylock draws the lock screen; swayidle decides when to show it.
  # The NixOS-side PAM service for swaylock is provided by niri-flake's module
  # (security.pam.services.swaylock), without which unlocking always fails.
  # The lock screen config is dotfiles/swaylock/config, linked from the repo in
  # modules/home/dotfiles/default.nix. Nix only installs swaylock-effects; the
  # package path below is what the locker commands use.
  programs.swaylock.package = swaylockPackage;
  home.packages = [swaylockPackage lockScreen];

  services.swayidle = {
    enable = true;

    timeouts = [
      # Dim first as a warning, restore on activity.
      {
        timeout = 240;
        command = "${pkgs.brightnessctl}/bin/brightnessctl -s set 10%";
        resumeCommand = "${pkgs.brightnessctl}/bin/brightnessctl -r";
      }
      {
        timeout = 300;
        command = "${lockScreen}/bin/lock-screen";
      }
      # Blank the outputs after locking rather than suspending outright; the
      # laptop lid handles suspend.
      {
        timeout = 360;
        command = "${pkgs.niri}/bin/niri msg action power-off-monitors";
      }
    ];

    events = {
      # Lock before the machine sleeps, so resuming never shows the desktop.
      before-sleep = "${lockScreen}/bin/lock-screen";
      # `loginctl lock-session` (bound to the lid switch in dotfiles/niri/config.kdl)
      # arrives here.
      lock = "${lockScreen}/bin/lock-screen";
    };
  };
}
