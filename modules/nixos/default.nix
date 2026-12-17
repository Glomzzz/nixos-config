_: {
  imports = [
    # Overlays, Nix settings, login shell, sops host key and the other modules that the Mac mini uses as well.
    ../shared
    ./core
    ./desktop
    ./programs
    ./security
    ../services/nixos
  ];
}
