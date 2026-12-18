# The desktop's only display is HDMI-A-1. Its position is the one the shared
# niri settings always gave it; x=1707 is sized to the laptop panel's logical
# width, so set x = 0 here if this monitor should sit at the origin.
# 1.5 gives 2560x1440 logical pixels on the 3840x2160 panel. The XWayland
# base scale in hardware/geekpro-17irr/gpu.nix must match this value.
_: {
  programs.niri.hostConfig = ''
    output "HDMI-A-1" {
        scale 1.5
        position x=1707 y=0
    }
  '';
}
