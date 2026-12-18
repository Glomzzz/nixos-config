# Concord (https://github.com/concord-net/concord) is the host's proxy core (plans/concord-migration.md). It binds
# the listeners 20170-20172, 20174 and 9090 and the TUN device mihomo0, and runs as the system user mihomo, which
# the kill switch in proxy-support.nix exempts. The profile is rendered from the sops secrets by render.nu (--core
# concord). Concord keeps its home in /run/concord, a tmpfs, so the rendered node credentials (Concord copies the
# profile into its home) never reach the disk. What must outlive a reboot, the dashboard secret and the encrypted
# node cache, is in /var/lib/mihomo; the names of the user, the device and the directory predate Concord.
{
  config,
  lib,
  pkgs,
  hostname,
  secretFiles,
  username,
  ...
}:
let
  cfg = config.services.concord;
  common = import ./mihomo/common.nix {
    inherit
      config
      lib
      pkgs
      hostname
      secretFiles
      ;
  };
  inherit (common)
    stateDir
    gpgRecipient
    base
    renderer
    seeds
    yubikeyPub
    path
    vlessArgs
    vlessLoadCredential
    warpArgs
    warpLoadCredential
    tunDns
    ;
  check = common.concordCheck;

  concord = pkgs.concord-proxy;
  runDir = "/run/concord";
  # mihomo-unlock (proxy-support.nix) writes the decrypted node cache here and creates the directory itself.
  unlockedFile = "/run/mihomo/unlocked-nodes.json";
  capabilities = [
    "CAP_NET_ADMIN"
  ]
  ++ lib.optionals cfg.processLookup [
    "CAP_SYS_PTRACE"
    "CAP_DAC_READ_SEARCH"
  ];

  baseFile = common.concordBaseFile {
    inherit base;
    extra = cfg.extra;
    profile = cfg.profile;
  };

  # The rule lists are read from the home directory, which starts empty on every boot. They are seeded only when
  # missing, so a provider update survives a restart of the service. Concord refuses a provider path that crosses a
  # symlink, so the copy dereferences the farm's links (cp -L).
  seedDir = pkgs.linkFarm "concord-ruleset-seeds" (
    lib.mapAttrsToList (name: seed: {
      name = "${name}.list";
      path = seed;
    }) seeds
  );
in
{
  imports = [
    (lib.mkRemovedOptionModule [
      "services"
      "proxyCore"
    ] "Concord is the only proxy core; remove the setting.")
    (lib.mkRemovedOptionModule [
      "services"
      "concord"
      "alternateBootEntry"
    ] "There is no other core to start from a boot entry; remove the setting.")
  ];

  options.services.concord = {
    filesystemSandbox = lib.mkEnableOption "mount-namespace sandboxing of the service (ProtectSystem=strict, ProtectHome, PrivateTmp, ProtectKernel*, ProtectControlGroups, ProtectClock, ProtectHostname); it stops Concord from naming the process behind a connection, so PROCESS-NAME rules (the Steam list in base.nix) stop matching";
    processLookup = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Let Concord name the process behind a connection, which the PROCESS-NAME rules (nix-daemon, tailscaled and the
        Steam list in base.nix) need. It adds CAP_SYS_PTRACE and CAP_DAC_READ_SEARCH to the unit. Concord finds the
        owner by reading /proc/<pid>/fd of the socket's owner: that directory is mode 0500 and owned by the target
        process, so the user mihomo needs CAP_DAC_READ_SEARCH to open it and CAP_SYS_PTRACE to read the links (measured
        with systemd-run as UID 982: neither one alone works).

        The price: CAP_DAC_READ_SEARCH lets this network-facing process read any file on the host, including
        /run/secrets and ssh keys. Set it to false to keep only CAP_NET_ADMIN; the PROCESS-NAME rules then never match.
      '';
    };
  };

  config = {
    systemd.services.concord = {
      description = "Concord proxy";
      wantedBy = [ "multi-user.target" ];
      wants = [ "network-online.target" ];
      after = [ "network-online.target" ];
      # Keep retrying at boot until the subscription is reachable; never give up.
      startLimitIntervalSec = 0;
      serviceConfig = {
        User = "mihomo";
        Group = "mihomo";
        LoadCredential = [
          "subscription:${path "v2raya/subscription"}"
        ]
        ++ vlessLoadCredential
        ++ warpLoadCredential;
        ExecStartPre = [
          "${pkgs.coreutils}/bin/mkdir -p ${runDir}/ruleset"
          "${pkgs.coreutils}/bin/cp -rnTL --no-preserve=mode ${seedDir} ${runDir}/ruleset"
          "${renderer}/bin/mihomo-render --core concord --dashboard-port ${toString cfg.dashboardPort} --base ${baseFile} --subscription-file %d/subscription ${vlessArgs} ${warpArgs} --clash-secret-file ${stateDir}/clash-secret --cache-file ${stateDir}/nodes.gpg --unlocked-file ${unlockedFile} --gpg ${pkgs.gnupg}/bin/gpg --gpg-home ${runDir}/gnupg --gpg-keyring ${yubikeyPub} --gpg-recipient ${gpgRecipient} --output ${runDir}/profile.json"
          "${check}/bin/concord-check ${runDir}/profile.json --concord ${lib.getExe concord}"
        ];
        # The core copies the profile into its home as config.yaml and re-reads this file on SIGHUP. It stays JSON
        # because render.nu reads the previous nodes back from it when the subscription is unreachable.
        ExecStart = "${lib.getExe concord} run -c ${runDir}/profile.json -d ${runDir}";
        ExecReload = "${pkgs.coreutils}/bin/kill -HUP $MAINPID";
        # Runs as root ("+") after start, once the TUN exists. Concord asks resolved itself, but resolvectl needs
        # polkit for that, which this user lacks.
        ExecStartPost = [ "+${tunDns}/bin/mihomo-tun-dns" ];
        StateDirectory = "mihomo";
        StateDirectoryMode = "0700";
        RuntimeDirectory = "concord";
        RuntimeDirectoryMode = "0700";
        RuntimeDirectoryPreserve = "yes";
        Restart = "on-failure";
        RestartSec = "30s";
        UMask = "0077";
        LimitCORE = 0;

        # The TUN and its routes need CAP_NET_ADMIN. No raw socket: ICMP through the TUN uses an unprivileged
        # datagram socket. No privileged port: every listener is above 1023. processLookup adds the two capabilities
        # that reading another user's /proc/<pid>/fd takes (see its description).
        AmbientCapabilities = capabilities;
        CapabilityBoundingSet = capabilities;
        NoNewPrivileges = true;
        LockPersonality = true;
        RestrictRealtime = true;
        RestrictSUIDSGID = true;
        RestrictNamespaces = true;
        RestrictAddressFamilies = [
          "AF_INET"
          "AF_INET6"
          "AF_NETLINK"
          "AF_UNIX"
        ];
        SystemCallArchitectures = "native";
        SystemCallFilter = [ "@system-service" ];
        # Closed device policy: only the TUN device beyond the always-allowed pseudo devices.
        DevicePolicy = "closed";
        DeviceAllow = [ "/dev/net/tun rw" ];
      }
      // lib.optionalAttrs cfg.filesystemSandbox {
        # Each of these gives the unit its own mount namespace. In that namespace Concord no longer names the
        # process behind a connection (measured with an unprivileged run: the connection's process field stays empty),
        # which PROCESS-NAME rules need, so they are off by default.
        ProtectSystem = "strict";
        ProtectHome = true;
        PrivateTmp = true;
        ProtectControlGroups = true;
        ProtectKernelModules = true;
        ProtectKernelLogs = true;
        ProtectClock = true;
        ProtectHostname = true;
      };
    };

    # metacubexd and zashboard, as plain files on loopback. They live and die with concord.service.
    systemd.services.concord-dashboard = {
      description = "Concord dashboard (static files)";
      bindsTo = [ "concord.service" ];
      after = [ "concord.service" ];
      wantedBy = [ "concord.service" ];
      environment = {
        SERVER_HOST = "127.0.0.1";
        SERVER_PORT = toString cfg.dashboardPort;
        SERVER_ROOT = "${pkgs.metacubexd}";
        SERVER_FALLBACK_PAGE = "${pkgs.metacubexd}/index.html";
        SERVER_LOG_LEVEL = "warn";
      };
      serviceConfig = {
        ExecStart = lib.getExe pkgs.static-web-server;
        DynamicUser = true;
        NoNewPrivileges = true;
        ProtectSystem = "strict";
        ProtectHome = true;
        PrivateTmp = true;
        PrivateDevices = true;
        PrivateUsers = true;
        CapabilityBoundingSet = "";
        RestrictAddressFamilies = [
          "AF_INET"
          "AF_INET6"
        ];
        SystemCallFilter = [ "@system-service" ];
        SystemCallArchitectures = "native";
        LockPersonality = true;
        ProtectKernelTunables = true;
        ProtectKernelModules = true;
        ProtectControlGroups = true;
        RestrictNamespaces = true;
        RestrictRealtime = true;
        MemoryDenyWriteExecute = true;
        Restart = "on-failure";
      };
    };

    # Permit this local user to control the Concord unit.
    security.polkit.extraConfig = ''
      polkit.addRule(function(action, subject) {
        if (action.id === "org.freedesktop.systemd1.manage-units"
            && subject.user === ${builtins.toJSON username}
            && subject.active && subject.local
            && typeof action.lookup === "function"
            && action.lookup("unit") === "concord.service"
            && ["start", "stop", "restart", "reload"].indexOf(action.lookup("verb")) !== -1) {
          return polkit.Result.YES;
        }
      });
    '';
  };
}
