# NixOS side of Home Manager: the Linux-only home modules. The wiring shared with nix-darwin is
# modules/shared/home-manager.
{ username, ... }: {
  home-manager.users.${username}.imports = [ ../../home/linux.nix ];
}
