# Linux-only user services (systemd user units, udisks, MPRIS, PipeWire).
_: {
  imports = [
    ./easyeffects.nix
    ./mac-mini-smb.nix
    ./playerctld.nix
    ./plannotator-inbox.nix
    ./udiskie.nix
  ];
}
