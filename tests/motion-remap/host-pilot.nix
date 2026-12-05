# Temporary boundary-only pilot configuration. Never imported by the default host.
{username, ...}: {
  services.motion-remap = {
    enable = true;
    sessionUser = username;
    keyboardPath = "pci-0000:00:14.0-usb-0:3:1.0";
    gtkBoundaries = true;
  };
  home-manager.users.${username}.services.motion-remap = {
    enable = true;
    gtkBoundaries = true;
  };
  # Keep an independent deadline even if the supervisor loses contact.
  systemd.services.motion-remap.serviceConfig.RuntimeMaxSec = "5min";
}
