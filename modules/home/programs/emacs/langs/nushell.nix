{ pkgs, ... }: {
  home.packages = with pkgs; [
    nufmt
  ];
}
