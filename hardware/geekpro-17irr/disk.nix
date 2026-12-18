# Layout taken from /etc/nixos/hardware-configuration.nix on this machine.
_: {
  fileSystems = {
    "/" = {
      device = "/dev/disk/by-uuid/d97644c1-00d0-4f5c-86e8-a68f8d1fe9ef";
      fsType = "btrfs";
      options = [
        "subvol=root"
        "compress=zstd"
      ];
    };

    "/home" = {
      device = "/dev/disk/by-uuid/d97644c1-00d0-4f5c-86e8-a68f8d1fe9ef";
      fsType = "btrfs";
      options = [
        "subvol=home"
        "compress=zstd"
      ];
    };

    "/nix" = {
      device = "/dev/disk/by-uuid/d97644c1-00d0-4f5c-86e8-a68f8d1fe9ef";
      fsType = "btrfs";
      options = [
        "subvol=nix"
        "noatime"
        "compress=zstd"
      ];
    };

    "/boot" = {
      device = "/dev/disk/by-uuid/3FB1-419F";
      fsType = "vfat";
      options = [
        "fmask=0022"
        "dmask=0022"
      ];
    };
  };

  swapDevices = [
    { device = "/dev/disk/by-uuid/7cba9325-a7a6-4605-934f-580d34d84fd2"; }
  ];
}
