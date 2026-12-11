# Plannotator (`plannotator`): visual plan and code review for coding agents. Installed
# on every profile that imports the shared dev modules.
#
# Remote mode binds the review servers (plan review, code review, annotate) on 0.0.0.0
# instead of 127.0.0.1, so another device can open them. PLANNOTATOR_PORT fixes them to
# a small range, one port per open review, so several Pi sessions can each hold one;
# a single port would allow only one open review at a time. The Inbox ignores both and
# stays on 127.0.0.1. Remote mode also turns off live app annotation (annotating a
# running http://localhost app); --static snapshots still work.
#
# The firewall opens this range only on the tailnet and the approved home LAN, in
# hardware/zephyrus/addition/nixos/core/networking.nix, which reads PLANNOTATOR_PORT
# from here.
{pkgs, ...}: {
  home.packages = [pkgs.plannotator];

  home.sessionVariables = {
    PLANNOTATOR_REMOTE = "1";
    # Starts at 19432, upstream's remote-mode default port.
    PLANNOTATOR_PORT = "19432-19439";
  };
}
