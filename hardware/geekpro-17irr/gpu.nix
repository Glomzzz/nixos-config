# NVIDIA GeForce RTX 4060 Ti (10de:2803, AD106). The CPU has no integrated
# graphics, so this is the only GPU and no PRIME offload is configured.
{
  config,
  pkgs,
  ...
}:
{
  services.xserver.videoDrivers = [ "nvidia" ];

  hardware.graphics = {
    enable = true;
    enable32Bit = true;
    extraPackages = with pkgs; [
      nvidia-vaapi-driver
      vulkan-loader
    ];
  };

  hardware.nvidia = {
    # Ada GPUs are supported by the open kernel modules, which NVIDIA
    # recommends for Turing and newer.
    open = true;
    package = config.boot.kernelPackages.nvidiaPackages.latest;
    nvidiaSettings = true;
    modesetting.enable = true;
  };

  boot.kernelParams = [
    # Required for Wayland on NVIDIA.
    "nvidia-drm.modeset=1"
    "nvidia-drm.fbdev=1"
  ];

  environment.variables = {
    GBM_BACKEND = "nvidia-drm";
    __GLX_VENDOR_LIBRARY_NAME = "nvidia";
    LIBVA_DRIVER_NAME = "nvidia";
    # Same Wayland defaults as hardware/zephyrus/gpu; the niri settings expect
    # them to be set system-wide.
    MOZ_ENABLE_WAYLAND = "1";
    NIXOS_OZONE_WL = "1";

    # Per-monitor X11 scaling from the PR #452 xwayland-satellite (flake.nix).
    # Needs compositor scaling on; BASE_SCALE is ignored without it. 1.5 matches
    # the niri output scale, so the X screen is the panel's native 3840x2160 and
    # each X pixel is one physical pixel. Same pattern as hardware/zephyrus/gpu.
    XWAYLAND_SATELLITE_COMPOSITOR_SCALING = "1";
    XWAYLAND_SATELLITE_BASE_SCALE = "1.5";
  };
}
