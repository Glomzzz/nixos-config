{pkgs, ...}: let
  nuApplication = import ../../../../../modules/home/shell/nu-application.nix {
    inherit pkgs;
    nushell = pkgs.nushell;
  };
  # Use `steam-game-laptop %command%` as a game's Steam launch option when it
  # needs a fullscreen surface sized for the laptop panel. Dota 2 runs directly
  # on the desktop Xwayland display for Fcitx; other games use Gamescope.
  steamGameLaptop = nuApplication {
    name = "steam-game-laptop";
    runtimeInputs = [pkgs.coreutils];
    file = ./steam-game-laptop.nu;
    substitutions = {"@gamescope@" = "${pkgs.gamescope}/bin/gamescope";};
  };

  # Steam dropped STEAM_FORCE_DESKTOPUI_SCALING and the -forcedesktopscaling
  # switch (neither name survives in the 2026 client binaries). The desktop UI
  # scale is now the persisted `Accessibility/DesktopUIScale` value in
  # config.vdf, and Steam's dimension-based auto scale for this panel works out
  # to 1.0 - one CEF CSS pixel per physical pixel, i.e. 1/1.5 of every native
  # Wayland client on Niri's 1.5x output. Seed that value to 1.5 before each
  # start; the client reads it once at startup and writes the same value back
  # on exit, so a single successful start keeps it in place.
  steamWithUiScale = steam: let
    seedSteamUiScale = nuApplication {
      name = "steam-ui-scale";
      runtimeInputs = [pkgs.coreutils];
      file = ./steam-ui-scale.nu;
      substitutions = {"@steam@" = "${steam}/bin/steam";};
    };
  in
    # programs.steam.package is run through an `apply` that calls `.override`,
    # so the wrapper has to forward that to the Steam package it wraps instead
    # of hiding it.
    pkgs.symlinkJoin {
      name = "steam";
      paths = [steam];
      postBuild = ''
        rm -f $out/bin/steam
        ln -s ${seedSteamUiScale}/bin/steam-ui-scale $out/bin/steam
      '';
      passthru =
        # The module adds `steam-run` from this same option, and it goes through
        # an `apply` that calls `.override` with the system's extra libraries
        # and packages, so both have to be forwarded rather than hidden by the
        # wrapper. `run` only needs the FHS environment, which is unchanged.
        {inherit (steam) run run-free;}
        // {
          override = f: steamWithUiScale (steam.override f);
        };
    };
in {
  environment.systemPackages = with pkgs; [
    gamescope
    steamGameLaptop
  ];

  programs.steam = {
    enable = true;
    # Steam Link on Quest 3 uses Steam Remote Play for the local VR stream.
    remotePlay.openFirewall = true;
    # steamWithUiScale seeds the 1.5x desktop UI scale described above; the
    # nested override carries the arguments the module's `apply` extends.
    package = steamWithUiScale (pkgs.steam.override {
      # Do not pass -pipewire: it routes Steam's desktop/Remote Play capture
      # into the PipeWire+EGL pipeline that cannot initialize on NVIDIA
      # Wayland hosts (Steam logs "CDesktopCapturePipeWire: Couldn't initialize
      # EGL: 0x3001"; upstream valve-software/steam-for-linux#10315/#11913),
      # and the ALVR use case it was added for is gone.
      extraArgs = "";
      # SteamVR and every game launched by Steam must select the NVIDIA GPU.
      extraEnv = {
        # SteamVR bundles Qt5 with only the XCB platform plugin. The global
        # Wayland fallback value is interpreted literally by that runtime.
        QT_QPA_PLATFORM = "xcb";
        __GLX_VENDOR_LIBRARY_NAME = "nvidia";
        __NV_PRIME_RENDER_OFFLOAD = "1";
        __VK_LAYER_NV_optimus = "NVIDIA_only";
      };
    });
    fontPackages = with pkgs; [source-han-sans];
    extraPackages = with pkgs; [
      corefonts
      noto-fonts-cjk-sans
      source-han-sans
      # SteamVR's native monitor is a Qt5 application, and its vrserver also
      # needs host PipeWire/GBM/XKB libraries that the stock runtime lacks.
      qt5.qtbase
      qt5.qtmultimedia
      qt5.qtwayland
      libdrm
      libgbm
      pulseaudio
      pipewire
      libcap
      procps
      xkeyboard-config
    ];
    extraCompatPackages = with pkgs; [
      gamemode
      gamescope
      dxvk
      vkd3d
      mangohud
    ];
  };
}
