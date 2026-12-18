{ pkgs, ... }: {
  home.packages = with pkgs; [
    nil
    nixd
    nixfmt
    deadnix
    statix
  ];
}
