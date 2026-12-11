# Home Manager modules that only work on Linux: the Wayland desktop, systemd user units, and
# packages without a macOS build. Imported by the NixOS layer (modules/nixos/core/home-manager.nix).
{
  lib,
  username,
  ...
}: {
  imports = [
    ./desktop
    ./dotfiles/linux.nix
    ./programs/cli/linux.nix
    ./programs/communication.nix
    ./programs/dev/android.nix
    ./programs/dev/cockpit-tools.nix
    ./programs/dev/ix.nix
    ./programs/dev/logisim-evolution.nix
    ./programs/dev/openpgp-linux.nix
    ./programs/dev/plannotator.nix
    ./programs/emacs/integration.nix
    ./programs/emacs/service.nix
    ./programs/mail
    ./programs/multimedia.nix
    ./shell/foot.nix
    ../services/home/linux.nix
  ];

  home.homeDirectory = lib.mkForce "/home/${username}";
}
