# Cloudflare Tunnel "geekpro" on the GeekPro desktop only. Runs the remotely managed
# tunnel with the token from the GeekPro-specific SOPS file in nixos-secrets.
# Routes (hostname to local service) are set in the Cloudflare dashboard.
{
  config,
  pkgs,
  secretFiles,
  ...
}:
{
  sops.secrets."cloudflare/tunnels/geekpro/token".sopsFile = secretFiles.hosts.geekpro;

  systemd.services.cloudflared-geekpro = {
    description = "Cloudflare Tunnel geekpro";
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      ExecStart = "${pkgs.cloudflared}/bin/cloudflared tunnel --no-autoupdate run --token-file ${
        config.sops.secrets."cloudflare/tunnels/geekpro/token".path
      }";
      Restart = "on-failure";
      RestartSec = "5s";
    };
  };
}
