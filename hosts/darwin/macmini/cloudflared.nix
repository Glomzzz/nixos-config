# Cloudflare Tunnel connector for the Mac mini's tunnel. The tunnel carries private network routes and is
# managed in the Cloudflare dashboard, so this host only needs the tunnel token. cloudflared runs as its own
# system account, not as root; uid and gid 536 follow nix-darwin's own service accounts (531-535).
#
# The token comes from nixos-secrets hosts/macmini.yaml (cloudflare/tunnel/token). sops-nix decrypts it with the
# Mac's existing SSH host key, at activation and again at boot, as the laptop does with its host key. Until
# that file exists the connector is off and this module changes nothing.
{
  config,
  inputs,
  lib,
  pkgs,
  secretFiles,
  ...
}: let
  user = "_cloudflared";
  id = 536;
  home = "/var/lib/cloudflared";
  token = "cloudflare/tunnel/token";
  log = "${home}/cloudflared.log";
in {
  imports = [inputs.sops-nix.darwinModules.sops];

  config = lib.mkIf (secretFiles.hosts ? macmini) {
    sops = {
      defaultSopsFile = secretFiles.hosts.macmini;
      defaultSopsFormat = "yaml";
      age.sshKeyPaths = ["/etc/ssh/ssh_host_ed25519_key"];
      # The RSA host key is not a recipient, so GnuPG is not used.
      gnupg.sshKeyPaths = [];
      secrets.${token} = {
        owner = user;
        group = user;
      };
    };

    users.users.${user} = {
      uid = id;
      gid = id;
      inherit home;
      createHome = true;
      shell = "/usr/bin/false";
      description = "System user for cloudflared";
    };
    users.groups.${user} = {
      gid = id;
      description = "System group for cloudflared";
    };
    users.knownUsers = [user];
    users.knownGroups = [user];

    launchd.daemons.cloudflared.serviceConfig = {
      # --no-autoupdate: the version comes from pkgs/cloudflared.nix, not from cloudflared itself.
      # --token-file keeps the token out of the process list.
      ProgramArguments = [
        (lib.getExe pkgs.cloudflared)
        "tunnel"
        "--no-autoupdate"
        "run"
        "--token-file"
        config.sops.secrets.${token}.path
      ];
      # Gateway sends the lookups for private hostnames (mac.route.glomzzz.com) to this connector over TCP.
      # cloudflared would forward them to the resolver it found at start, which at home is the router, and the
      # router refuses DNS over TCP, so the names time out. 1.1.1.1 answers over TCP and knows the public
      # DNS-only records of those names.
      EnvironmentVariables.TUNNEL_DNS_RESOLVER_ADDRS = "1.1.1.1:53";
      UserName = user;
      GroupName = user;
      RunAtLoad = true;
      # Restarts after a crash, and at boot when cloudflared starts before sops-install-secrets has written the
      # token: it exits, and launchd starts it again after ThrottleInterval seconds.
      KeepAlive = true;
      ThrottleInterval = 30;
      StandardOutPath = log;
      StandardErrorPath = log;
    };
  };
}
