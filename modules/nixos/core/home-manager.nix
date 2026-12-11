# NixOS side of Home Manager: the wiring shared with nix-darwin plus the Linux-only home modules.
{username, ...}: {
  imports = [../../shared/home-manager];

  home-manager.users.${username}.imports = [../../home/linux.nix];
}
