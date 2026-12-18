{ pkgs, ... }: {
  # The locked nixos-unstable now packages 7.3.9, so the kernel source is no longer
  # overridden; only the laptop's WMI patch is applied to linux_7_3.
  # 7.2.1 previously broke eDP mode detection on this machine: validate the
  # laptop panel after booting an update and retain a known-good generation.
  boot.kernelPackages = pkgs.linuxPackagesFor (
    pkgs.linuxKernel.kernels.linux_7_3.override {
      # Ignore the firmware's ~10 s WMI event 0xE5 (reported as KEY_UNKNOWN).
      # Without this, fcitx5/Phono commits the pending pinyin when it fires.
      kernelPatches = [
        {
          name = "asus-nb-wmi-ignore-0xe5";
          patch = ./linux-asus-nb-wmi-ignore-0xe5.patch;
        }
      ];
    }
  );
}
