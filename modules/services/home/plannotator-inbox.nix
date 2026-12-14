{
  config,
  lib,
  osConfig,
  pkgs,
  ...
}: let
  nuApplication = import ../../home/shell/nu-application.nix {
    inherit pkgs;
    nushell = pkgs.nushell;
  };

  # The Inbox always binds 127.0.0.1. It refuses requests that carry a non-loopback
  # X-Forwarded-For, so an HTTP reverse proxy cannot front it. A plain TCP forwarder
  # passes the browser's own Host and Origin through, and the names below admit those
  # Hosts; a host opened by address adds that address through
  # plannotator.inbox.extraAllowedHosts, because the list matches exact names and .suffix
  # patterns, not addresses. The Inbox keeps its other checks: cross-site writes and
  # unknown Host names (DNS rebinding) are refused, and /mcp and the agent door answer
  # only a loopback Host. There is no login, though: anyone who reaches this port (the
  # firewall allows the tailnet, plus the approved home LAN on the laptop) can read
  # threads and reply to agents.
  lanPort = "34802";
  allowedHosts =
    [
      osConfig.networking.hostName # MagicDNS short name
      "${osConfig.networking.hostName}.local" # mDNS on the home LAN
      ".ts.net" # MagicDNS full name
    ]
    ++ config.plannotator.inbox.extraAllowedHosts;

  lanProxy = nuApplication {
    name = "plannotator-inbox-lan";
    runtimeInputs = [pkgs.plannotator];
    file = ./plannotator-inbox/lan-proxy.nu;
    substitutions = {"@proxyd@" = "${pkgs.systemd}/lib/systemd/systemd-socket-proxyd";};
  };

  followPackage = nuApplication {
    name = "plannotator-inbox-follow";
    runtimeInputs = [pkgs.plannotator pkgs.systemd];
    file = ./plannotator-inbox/follow-package.nu;
  };
in {
  options.plannotator.inbox.extraAllowedHosts = lib.mkOption {
    type = lib.types.listOf lib.types.str;
    default = [];
    example = ["100.64.0.1"];
    description = "Extra Host names, or .suffix patterns, the Inbox answers on, such as this machine's tailnet IPv4 address when the Inbox is opened by address instead of by name.";
  };

  config = {
    # The Inbox writes its own unit file (plannotator-inbox.service, with the data directory and login item),
    # and rewrites it when it runs. Home Manager therefore does not define the unit. It adds only a drop-in,
    # which systemd reads on top of that file and which survives the rewrites. CONNECT=0 keeps the Inbox from
    # connecting agents by editing their configs, which Home Manager owns. A plain `plannotator inbox` run would
    # do that.
    #
    # The unit file's ExecStart names the store path of whichever plannotator last wrote it, so a restart
    # would bring back that old version. The drop-in replaces ExecStart with the installed package instead.
    xdg.configFile."systemd/user/plannotator-inbox.service.d/connect.conf".text = ''
      [Service]
      ExecStart=
      ExecStart=${lib.getExe pkgs.plannotator} inbox --no-open
      Environment=PLANNOTATOR_INBOX_CONNECT=0
      Environment=PLANNOTATOR_ALLOWED_HOSTS=${builtins.concatStringsSep "," allowedHosts}
    '';

    # After each switch, restart a running Inbox whose version differs from the installed package. This
    # follows what Nix installs; it never fetches a newer plannotator.
    home.activation.plannotatorInboxFollow = lib.hm.dag.entryAfter ["reloadSystemd"] ''
      run ${followPackage}/bin/plannotator-inbox-follow
    '';

    # The Inbox from other devices: port 34802 on every address, forwarded to the Inbox's
    # loopback port. The tailnet is opened by modules/services/nixos/plannotator-firewall.nix
    # on every host, and the approved home LAN by hosts/nixos/zephyrus/nixos/core/networking.nix.
    systemd.user.sockets.plannotator-inbox-lan = {
      Unit.Description = "Plannotator Inbox on the LAN and tailnet";
      Socket.ListenStream = lanPort;
      Install.WantedBy = ["sockets.target"];
    };
    systemd.user.services.plannotator-inbox-lan = {
      Unit = {
        Description = "Forward the Plannotator Inbox LAN socket to the Inbox";
        Requires = ["plannotator-inbox-lan.socket"];
        Wants = ["plannotator-inbox.service"];
        # A restarted Inbox may come back on another port; stopping the proxy with it makes the next
        # connection read the new one.
        PartOf = ["plannotator-inbox.service"];
        After = ["plannotator-inbox-lan.socket" "plannotator-inbox.service"];
      };
      Service.ExecStart = "${lanProxy}/bin/plannotator-inbox-lan";
    };
  };
}
