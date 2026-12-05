{
  pkgs,
  nushell,
}: let
  nuApplication = import ../../../shell/nu-application.nix {inherit pkgs nushell;};
in {
  # asusd owns this host's Quiet/Balanced/Performance profiles, not TLP or PPD.
  setProfile = nuApplication {
    name = "waybar-set-profile";
    runtimeInputs = [pkgs.asusctl pkgs.coreutils pkgs.libnotify];
    file = ./scripts/set-profile.nu;
  };

  # A transient user unit owns the idle inhibitor across bar restarts. It does
  # not inhibit sleep, so the lid still suspends and before-sleep still locks.
  idleInhibit = nuApplication {
    name = "waybar-idle-inhibit";
    runtimeInputs = [pkgs.coreutils pkgs.systemd pkgs.libnotify];
    file = ./scripts/idle-inhibit.nu;
  };

  weatherScript = nuApplication {
    name = "waybar-weather";
    runtimeInputs = [pkgs.curl];
    file = ./scripts/weather.nu;
  };

  netspeed = nuApplication {
    name = "waybar-netspeed";
    runtimeInputs = [pkgs.coreutils pkgs.networkmanager];
    file = ./scripts/netspeed.nu;
  };
}
