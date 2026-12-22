# The Zephyrus laptop (nixosConfigurations.nixos, hostname "nixos"): the shared NixOS host
# settings, the laptop's hardware, and the features only this machine has. nixos/, home/
# and services/ mirror the shared modules/ tree (see README).
{ username, ... }: {
  imports = [
    ../shared.nix
    ../../../hardware/zephyrus
    ./nixos/core/networking.nix
    ./nixos/programs/android.nix
    ./nixos/programs/steam.nix
    ./nixos/programs/vr.nix
    ./nixos/services/openssh.nix
    ./nixos/services/plannotator-inbox.nix
    ./nixos/services/wivrn.nix
  ];

  home-manager.users.${username}.imports = [
    ./home/desktop/niri/outputs.nix
    ./home/programs/documents.nix
    ./home/programs/gaming
    ./home/services/power-alerts.nix
    ./home/shell/ssh.nix
  ];
}
