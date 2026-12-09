{pkgs, ...}: {
  # Pinned to the 7.3.8 stable point release. The locked nixos-unstable ships
  # 7.3.7, so this overrides only the kernel. Drop the override and use
  # pkgs.linuxPackages_latest once nixos-unstable packages 7.3.8 or newer.
  # 7.2.1 previously broke eDP mode detection on this machine: validate the
  # laptop panel after booting an update and retain a known-good generation.
  boot.kernelPackages = pkgs.linuxPackagesFor (pkgs.linuxKernel.kernels.linux_7_3.override {
    argsOverride = rec {
      version = "7.3.8";
      modDirVersion = version;
      src = pkgs.fetchurl {
        url = "mirror://kernel/linux/kernel/v7.x/linux-${version}.tar.xz";
        hash = "sha256-kuEY837JlxuyD5EUTMWQf6xK94mfYBCWgc4kYuDiLuw=";
      };
    };
    # Ignore the firmware's ~10 s WMI event 0xE5 (reported as KEY_UNKNOWN).
    # Without this, fcitx5/Phono commits the pending pinyin when it fires.
    kernelPatches = [
      {
        name = "asus-nb-wmi-ignore-0xe5";
        patch = ../../patches/linux-asus-nb-wmi-ignore-0xe5.patch;
      }
    ];
  });
}
