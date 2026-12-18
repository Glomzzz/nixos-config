# Python 3 interpreter on the GeekPro desktop only. Installs the nixpkgs python3 system-wide.
{ pkgs, ... }: {
  environment.systemPackages = [ pkgs.python3 ];
}
