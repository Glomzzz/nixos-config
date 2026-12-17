# User services shared by every host. The Linux-only ones are in ./linux.nix.
_: {
  imports = [
    ./syncthing.nix
  ];
}
