{
  config,
  lib,
  osConfig,
  pkgs,
  ...
}:
let
  # The Inbox always binds 127.0.0.1. It refuses requests that carry a non-loopback
  # X-Forwarded-For, so an HTTP reverse proxy cannot front it. A plain TCP forwarder
  # passes the browser's own Host and Origin through, and the names in
  # services.plannotator-inbox.allowedHosts (modules/shared/plannotator-inbox.nix) admit those
  # Hosts. The Inbox keeps its other checks: cross-site writes and
  # unknown Host names (DNS rebinding) are refused, and /mcp and the agent door answer
  # only a loopback Host. There is no login, though: anyone who reaches this port (the
  # firewall allows the tailnet, plus the approved home LAN on the laptop) can read
  # threads and reply to agents.
  inbox = osConfig.services.plannotator-inbox;
  lanPort = toString inbox.lanPort;
  inherit (inbox) allowedHosts;

  lanProxy = pkgs.writeNuApplication {
    name = "plannotator-inbox-lan";
    runtimeInputs = [ pkgs.plannotator ];
    file = ./plannotator-inbox/lan-proxy.nu;
    substitutions = {
      "@proxyd@" = "${pkgs.systemd}/lib/systemd/systemd-socket-proxyd";
    };
  };

  serve = import ../../shared/plannotator-inbox/serve.nix { inherit lib pkgs; };

  followPackage = pkgs.writeNuApplication {
    name = "plannotator-inbox-follow";
    runtimeInputs = [
      pkgs.plannotator
      pkgs.systemd
    ];
    file = ./plannotator-inbox/follow-package.nu;
    substitutions."@follow@" = "${../../shared/plannotator-inbox/follow.nu}";
  };
in
{
  config = {
    # Plannotator can rewrite or remove its login unit under XDG_CONFIG_HOME. A drop-in alone
    # leaves a running service active but not-found and unable to restart. Supply a lower-priority
    # unit under XDG_DATA_HOME, without enabling it or taking over the app's login setting.
    xdg.dataFile."systemd/user/plannotator-inbox.service".text = ''
      [Unit]
      Description=Plannotator Inbox

      [Service]
      ExecStart=${lib.getExe serve}
      Restart=on-failure
      RestartSec=5
    '';

    # Both base units get the installed binary, not the store path of the CLI that wrote the
    # login unit. Home Manager owns the agent configs, so never let the Inbox rewrite them.
    xdg.configFile."systemd/user/plannotator-inbox.service.d/connect.conf".text = ''
      [Service]
      ExecStart=
      ExecStart=${lib.getExe serve}
      Environment="XDG_DATA_HOME=${config.xdg.dataHome}"
      Environment=PLANNOTATOR_INBOX_CONNECT=0
      Environment=PLANNOTATOR_ALLOWED_HOSTS=${builtins.concatStringsSep "," allowedHosts}
    '';

    # A detached Inbox can outlive a reload even when the user unit is inactive. Check both
    # the serving PID and the installed version, without failing activation on a missing user bus.
    home.activation.plannotatorInboxFollow = lib.hm.dag.entryAfter [ "reloadSystemd" ] ''
      XDG_DATA_HOME=${lib.escapeShellArg config.xdg.dataHome} run ${followPackage}/bin/plannotator-inbox-follow \
        || echo "plannotator: could not verify the systemd Inbox" >&2
    '';

    # The Inbox from other devices: port 34802 on every address, forwarded to the Inbox's
    # loopback port. The tailnet is opened by modules/nixos/services/plannotator-firewall.nix
    # on every host, and the approved home LAN by hosts/nixos/zephyrus/nixos/core/networking.nix.
    systemd.user.sockets.plannotator-inbox-lan = {
      Unit.Description = "Plannotator Inbox on the LAN and tailnet";
      Socket.ListenStream = lanPort;
      Install.WantedBy = [ "sockets.target" ];
    };
    systemd.user.services.plannotator-inbox-lan = {
      Unit = {
        Description = "Forward the Plannotator Inbox LAN socket to the Inbox";
        Requires = [ "plannotator-inbox-lan.socket" ];
        Wants = [ "plannotator-inbox.service" ];
        # A restarted Inbox may come back on another port; stopping the proxy with it makes the next
        # connection read the new one.
        PartOf = [ "plannotator-inbox.service" ];
        After = [
          "plannotator-inbox-lan.socket"
          "plannotator-inbox.service"
        ];
      };
      Service = {
        Environment = [ "XDG_DATA_HOME=${config.xdg.dataHome}" ];
        ExecStart = "${lanProxy}/bin/plannotator-inbox-lan";
      };
    };
  };
}
