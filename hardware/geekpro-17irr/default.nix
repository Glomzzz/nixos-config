# Lenovo GeekPro-17IRR desktop: Intel i5-14400F (no iGPU), NVIDIA RTX 4060 Ti
# (AD106), Realtek r8169 Ethernet, Realtek RTL8852BE Wi-Fi/Bluetooth, and a
# single 1 TB NVMe with btrfs root/home/nix subvolumes. The hardware-independent
# modules (CPU, audio, Bluetooth, graphics stack, input, snapshots, storage health)
# come from ../common, which every hardware directory imports.
{
  lib,
  modulesPath,
  ...
}:
{
  imports = [
    (modulesPath + "/installer/scan/not-detected.nix")
    ../common
    ./audio.nix
    ./boot.nix
    ./disk.nix
    ./gpu.nix
  ];

  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
  # Wi-Fi (rtw89) and Bluetooth firmware ship in the redistributable set.
  hardware.enableRedistributableFirmware = true;
}
