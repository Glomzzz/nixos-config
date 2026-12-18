# Cachix client, shared by NixOS and nix-darwin.
{ pkgs, ... }: {
  environment.systemPackages = [ pkgs.cachix ];
}
