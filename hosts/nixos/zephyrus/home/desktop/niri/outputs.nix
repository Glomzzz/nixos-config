# Laptop panel plus the external monitors: the LG stacked above it, or another
# monitor on HDMI-A-1 to its right. Split from the shared niri config because
# eDP-1 exists only on the Zephyrus laptop.
#
# Written as host KDL (programs.niri.hostConfig, modules/home/desktop/niri/host.nix): niri's config is the file
# linked from dotfiles/niri/config.kdl, which includes the generated host.kdl.
{
  # niri has no X11-style "primary output" flag. The two things that decide
  # which screen behaves as primary are where each output sits in the global
  # coordinate space and which one takes focus at startup, so both are pinned
  # to the laptop panel. Without this niri places outputs automatically and
  # sorts by name, which can hand the initial focus to the external monitor
  # whenever the dock is attached.
  programs.niri.hostConfig = ''
    // Scales are pinned rather than left to niri's DPI heuristic so the
    // positions below stay valid. 2560x1600 at scale 1.5 is 1706.67 logical
    // pixels wide. Overlapping outputs make niri discard explicit positions and
    // auto-place everything, so keep the positions non-overlapping.
    //
    // niri uses the first output block that matches, so the LG block comes first.
    // The LG is matched by make, model and serial from `niri msg outputs`, so
    // this rule only applies when the LG is the monitor on HDMI-A-1. The LG
    // (3840x2160) at scale 1.5 is 2560x1440 logical pixels, so y = -1440 stacks
    // it directly on top of eDP-1 (top edge y = 0). x = 0 aligns the left edges.
    // Adjust x to center it (about -427).
    output "LG Electronics LG HDR 4K 0x0000B0DC" {
        scale 1.5
        position x=0 y=-1440
    }
    output "eDP-1" {
        scale 1.5
        focus-at-startup
        position x=0 y=0
        // On-demand avoids flicker while idle and lets fullscreen games request VRR.
        variable-refresh-rate on-demand=true
    }
    // Any other monitor on the HDMI-A-1 port.
    output "hdmi-a-1" {
        scale 1.0
        position x=1707 y=0
    }
  '';
}
