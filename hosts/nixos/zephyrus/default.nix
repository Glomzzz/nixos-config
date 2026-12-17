# The Zephyrus laptop (nixosConfigurations.nixos, hostname "nixos"): the shared NixOS host
# settings, the laptop's hardware, and the features only this machine has. nixos/, home/
# and services/ mirror the shared modules/ tree (see README).
{username, ...}: {
  imports = [
    ../shared.nix
    ../../../hardware/zephyrus
    ./nixos/core/networking.nix
    ./nixos/desktop/session.nix
    ./nixos/programs/android.nix
    ./nixos/programs/steam.nix
    ./nixos/programs/vr.nix
    ./services/nixos/plannotator-inbox.nix
    ./services/nixos/wivrn.nix
  ];

  home-manager.users.${username}.imports = [
    ./home/desktop/niri/outputs.nix
    ./home/programs/documents.nix
    ./home/programs/gaming
    ./services/home/power-alerts.nix
  ];
}
