# Zephyrus laptop hardware: boot, disk, GPU, kernel, power. The host composition
# (shared settings and laptop-only features) is hosts/nixos/zephyrus.
{
  modulesPath,
  pkgs,
  ...
}: {
  nixpkgs.hostPlatform = "x86_64-linux";

  imports = [
    # Graphics crash. Disable for now.
    #  <nixos-hardware/asus/zephyrus/gu605my>
    ../common
    ./gpu
    ./disk.nix
    ./power.nix
    ./boot.nix
    ./asus.nix
    ./kernel.nix
    ./dmi-guard.nix
    (modulesPath + "/installer/scan/not-detected.nix")
  ];

  hardware.enableAllFirmware = true;
  hardware.enableRedistributableFirmware = true;
  environment.systemPackages = with pkgs; [
    thunderbolt
  ];
}
