# D2 diagram language compiler, installed on the GeekPro desktop only. Uses the
# nixpkgs package, which tracks the latest upstream release (v0.9.0).
{ pkgs, ... }: {
  home.packages = [ pkgs.d2 ];
}
