# frp client for the Mac mini's two Minecraft TCP tunnels. It replaces the hand-installed
# /Users/glom/frp/frpc (0.72.0) and /Library/LaunchDaemons/com.frp.frpc.plist (label com.frp.frpc),
# which the Homebrew step boots out and deletes.
#
# The configuration is frpc-config.nix rendered to JSON; the only secret, the auth token, comes from
# nixos-secrets hosts/macmini.yaml (frp/token) through sops-nix, decrypted with the Mac's SSH host
# key like mihomo's. frp templates the config file before parsing it, so frpc-start exports the
# token as FRP_TOKEN and the token stays out of the Nix store. Until hosts/macmini.yaml exists this
# module declares nothing, exactly like cloudflared.nix.
{
  config,
  lib,
  pkgs,
  secretFiles,
  username,
  ...
}: let
  token = "frp/token";
  logDir = "/Users/${username}/Library/Logs";
  configFile = pkgs.writeText "frpc.json" (builtins.toJSON (import ./frpc-config.nix {tokenEnv = "FRP_TOKEN";}));
  # A plain /bin/sh launcher: it reads one file and replaces itself with frpc.
  start = pkgs.writeShellScriptBin "frpc-start" ''
    set -eu
    FRP_TOKEN="$(cat ${lib.escapeShellArg config.sops.secrets.${token}.path})"
    if [ -z "$FRP_TOKEN" ]; then
      echo "frpc-start: the frp token is empty" >&2
      exit 1
    fi
    export FRP_TOKEN
    exec ${lib.getExe' pkgs.frp "frpc"} -c "${configFile}"
  '';
in {
  # cloudflared.nix already imports the Darwin sops module. Keep the per-secret source explicit so
  # frpc and cloudflared can use the same document without a default.
  config = lib.mkIf (secretFiles.hosts ? macmini) {
    sops = {
      age.sshKeyPaths = ["/etc/ssh/ssh_host_ed25519_key"];
      gnupg.sshKeyPaths = [];
      secrets.${token} = {
        sopsFile = secretFiles.hosts.macmini;
        format = "yaml";
        # frpc runs as the user, so the user must be able to read the decrypted token.
        owner = username;
        mode = "0400";
      };
    };

    launchd.daemons.frpc.serviceConfig = {
      ProgramArguments = [(lib.getExe start)];
      UserName = username;
      RunAtLoad = true;
      KeepAlive = true;
      ThrottleInterval = 30;
      # frpc writes its own log to logDir/frpc.log and rotates it there.
      StandardOutPath = "/dev/null";
      StandardErrorPath = "${logDir}/frpc.err.log";
    };
  };
}
