{
  config,
  pkgs,
  ...
}: let
  wallpaper = ../../../../assets/e022.jpg;
  nuApplication = import ../../shell/nu-application.nix {
    inherit pkgs;
    nushell = config.programs.nushell.package;
  };
in {
  # `swww` was renamed to `awww` in nixpkgs (alias added 2026-03-22), and the
  # Home Manager module followed: services.swww is now services.awww. The old
  # names still resolve through deprecation shims, but are spelled out properly
  # here so no warnings appear on rebuild.
  # `--layer background` is already the daemon default, so no extra args are
  # needed here.
  services.awww.enable = true;

  # The daemon starts with no image loaded, so the wallpaper has to be set once
  # its socket exists. awww.service is a plain `simple` unit, so ordering after
  # it does not guarantee the socket is accepting connections yet - hence the
  # short retry rather than a bare one-shot call.
  systemd.user.services.awww-wallpaper = {
    Unit = {
      Description = "Set the desktop wallpaper with awww";
      ConditionEnvironment = "WAYLAND_DISPLAY";
      # `graphical-session.target` must be listed here even though awww.service
      # already orders after it. A target is implicitly ordered *after* every
      # unit it wants, unless that unit orders itself against the target - so
      # omitting this makes the target wait on this unit while awww.service
      # waits on the target, and systemd breaks the resulting cycle by dropping
      # awww.service's start job.
      After = ["graphical-session.target" "awww.service"];
      Requires = ["awww.service"];
      PartOf = ["graphical-session.target"];
    };

    Service = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = let
        awww = "${pkgs.awww}/bin/awww";
        setWallpaper = nuApplication {
          name = "awww-set-wallpaper";
          runtimeInputs = [pkgs.coreutils];
          text = builtins.replaceStrings ["@awww@" "@wallpaper@"] [awww "${wallpaper}"] (builtins.readFile ./scripts/awww-set-wallpaper.nu);
        };
      in "${setWallpaper}/bin/awww-set-wallpaper";
    };

    Install = {
      WantedBy = ["graphical-session.target"];
    };
  };
}
