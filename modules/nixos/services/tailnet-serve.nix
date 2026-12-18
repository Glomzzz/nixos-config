# Publishes services on this host's tailnet name through its own tailscaled (docs/tailnet-serve.md).
# The options are in modules/shared/tailnet-serve/options.nix. The unit exists on every host that runs
# tailscaled, so a dropped entry is cleaned up even when the set becomes empty.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.services.tailnet-serve;
  inherit (import ../../shared/tailnet-serve/manifest.nix { inherit lib pkgs cfg; }) apply manifest;
in
{
  config = lib.mkIf config.services.tailscale.enable {
    # tailscaled's own set step applies the operator, so it needs no code here.
    services.tailscale.extraSetFlags = lib.optional (cfg.operator != null) "--operator=${cfg.operator}";

    systemd.services.tailnet-serve = {
      description = "Publish declared services on the tailnet (tailscale serve)";
      after = [
        "tailscaled.service"
        "tailscaled-set.service"
      ];
      wants = [ "tailscaled.service" ];
      wantedBy = [ "multi-user.target" ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        # The manifest path is in the command line, so a changed set restarts the unit on switch.
        ExecStart = "${lib.getExe apply} --tailscale ${lib.getExe config.services.tailscale.package} --manifest ${manifest} --state /var/lib/tailnet-serve/managed.json";
        StateDirectory = "tailnet-serve";
        StateDirectoryMode = "0700";
        # tailscaled may still be starting, or waiting for a login, at boot.
        Restart = "on-failure";
        RestartSec = "30s";
        # The CLI only talks to tailscaled's unix socket.
        NoNewPrivileges = true;
        ProtectSystem = "strict";
        ProtectHome = true;
        PrivateTmp = true;
        RestrictAddressFamilies = [ "AF_UNIX" ];
      };
      unitConfig = {
        StartLimitIntervalSec = 600;
        StartLimitBurst = 5;
      };
    };
  };
}
