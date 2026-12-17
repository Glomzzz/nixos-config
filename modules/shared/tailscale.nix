# Tailscale, shared by NixOS and nix-darwin. On macOS this is the open-source tailscaled as a
# launchd daemon, managed with the tailscale CLI (no menu-bar app). Other hosts reach the Mac mini
# by its tailnet name mac-mini (pkgs/by-name/ssh-proxy-mac-mini/ssh-proxy-mac-mini.nu, the SMB mount, the restic backup), so
# it logs in with `sudo tailscale up --hostname=mac-mini` after the old node is deleted.
_: {
  services.tailscale = {
    enable = true;
  };
}
