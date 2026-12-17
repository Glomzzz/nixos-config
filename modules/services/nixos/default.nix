_: {
  imports = [
    ./docker.nix
    ./maintenance-alerts.nix
    ./mac-mini-backup.nix
    ./mihomo.nix
    ./concord.nix
    ./openssh.nix
    ./plannotator-firewall.nix
    ./printing.nix
    ./selector4nix.nix
    ./tailnet-serve.nix
    ../../shared/tailnet-serve/options.nix
    ../../shared/tailscale.nix
    ../../shared/plannotator-inbox.nix
    ./udisks2.nix
  ];
}
