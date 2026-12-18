{ pkgs }: {
  # asusd owns this host's Quiet/Balanced/Performance profiles, not TLP or PPD.
  setProfile = pkgs.writeNuApplication {
    name = "waybar-set-profile";
    runtimeInputs = [
      pkgs.asusctl
      pkgs.coreutils
      pkgs.libnotify
    ];
    file = ./scripts/set-profile.nu;
  };

  # A transient user unit owns the idle inhibitor across bar restarts. It does
  # not inhibit sleep, so the lid still suspends and before-sleep still locks.
  idleInhibit = pkgs.writeNuApplication {
    name = "waybar-idle-inhibit";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.systemd
      pkgs.libnotify
    ];
    file = ./scripts/idle-inhibit.nu;
  };

  weatherScript = pkgs.writeNuApplication {
    name = "waybar-weather";
    runtimeInputs = [ pkgs.curl ];
    file = ./scripts/weather.nu;
  };

  # Shows SEL or NAV while keyd's selection or navigation layer is on (ryzome decisions 0020, 0024).
  keydLayer = pkgs.writeNuApplication {
    name = "waybar-keyd-layer";
    runtimeInputs = [ pkgs.keyd ];
    file = ./scripts/keyd-layer.nu;
  };

  netspeed = pkgs.writeNuApplication {
    name = "waybar-netspeed";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.networkmanager
    ];
    file = ./scripts/netspeed.nu;
  };
}
