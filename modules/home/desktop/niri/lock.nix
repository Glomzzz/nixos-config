{ config, pkgs, ... }:
let
  # The one entry point for locking: swayidle, Mod+Escape and the lid switch all use it.
  lockScreen = pkgs.writeNuApplication {
    name = "lock-screen";
    file = ./lock-screen.nu;
    runtimeInputs = [ pkgs.coreutils ];
    substitutions = {
      "@quickshell@" = "${pkgs.quickshell}/bin/quickshell";
      "@lockConfig@" = "${config.xdg.configHome}/quickshell/lock/shell.qml";
      "@relay@" = "${pkgs.yubikey-pin-relay}/bin/yubikey-pin-relay";
      "@systemctl@" = "${pkgs.systemd}/bin/systemctl";
      "@systemd-run@" = "${pkgs.systemd}/bin/systemd-run";
      "@loginctl@" = "${pkgs.systemd}/bin/loginctl";
    };
  };
in
{
  # Quickshell draws the lock screen; swayidle decides when to show it.
  # The NixOS-side PAM service (security.pam.services.quickshell-lock) is defined in
  # modules/nixos/security/yubikey.nix and howdy.nix; without it unlocking always fails.
  # The lock screen QML lives in dotfiles/quickshell/lock/, linked from the repo in
  # modules/home/dotfiles/linux.nix. lock-screen starts quickshell by its store path, so
  # it does not depend on PATH.
  home.packages = [ lockScreen ];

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
