# What NixOS and nix-darwin share, imported once by each platform: modules/nixos/default.nix and
# hosts/darwin/macmini/default.nix. A module here only sets options both platforms have. A module that needs a
# platform's own module (sops-nix, Home Manager) leaves importing that module to the platform.
# Not listed: docker.nix, which the Docker engine wrapper of each platform imports, and selector4nix.nix, which
# each platform imports next to its selector4nix module so that the substituters keep the order they had.
_: {
  imports = [
    ./overlays.nix
    ./nix-base.nix
    ./login-shell.nix
    ./cachix-client.nix
    ./tailscale.nix
    ./tailnet-serve/options.nix
    ./plannotator-inbox.nix
    ./sops-host-key.nix
    ./sops-pi.nix
    ./codex-default.nix
    ./mihomo/concord-options.nix
    ./home-manager
  ];
}
