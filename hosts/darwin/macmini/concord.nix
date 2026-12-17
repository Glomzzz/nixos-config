# The Mac mini's local proxy on Concord instead of mihomo (plans/concord-migration.md). Off by default; enable it
# with services.macmini-concord.enable and turn services.macmini-mihomo.enable off: both listen on 127.0.0.1:20172
# and the TUN, so an assertion refuses the two together. Same secrets, same rendering, same startup checks as
# mihomo.nix; only the core and its home directory differ.
#
# macOS has no tmpfs under /var/run, so, unlike NixOS, Concord's home (which holds a copy of the rendered profile)
# is a root-only directory on disk, as mihomo's rendered config already is.
{
  config,
  lib,
  pkgs,
  secretFiles,
  ...
}: let
  cfg = config.services.macmini-concord;
  shared = ../../../modules/shared/mihomo;
  # Shared with mihomo: the clash secret and the encrypted node cache outlive a core switch.
  stateDir = "/var/lib/mihomo";
  runDir = "/var/run/concord";
  concord = lib.getExe pkgs.concord;
  nuApplication = import ../../../modules/home/shell/nu-application.nix {
    inherit pkgs;
    nushell = pkgs.nushell;
  };
  extra = import (shared + "/concord-extra.nix") {inherit lib;};
  desktopBase = import (shared + "/base.nix") {
    dashboard = pkgs.metacubexd;
    platform = "darwin";
  };
  base = pkgs.writeText "concord-base.json" (builtins.toJSON (lib.recursiveUpdate (extra.extend desktopBase cfg.extra) cfg.profile));
  seeds = import (shared + "/rulesets.nix") {inherit pkgs;};
  renderer = nuApplication {
    name = "mihomo-render";
    runtimeInputs = [pkgs.coreutils];
    file = shared + "/render.nu";
  };
  check = nuApplication {
    name = "concord-check";
    file = shared + "/concord-check.nu";
  };
  subscription = "v2raya/subscription";
  credentials = lib.concatMap (region:
    map (field: {
      name = "vless/${region}/${field}";
      flag = "--vless-${region}-${lib.replaceStrings ["_"] ["-"] field}-file";
    }) ["host" "port" "uuid" "public_key" "short_id" "sni"])
  ["hk" "sg" "us"];
  secretPath = name: config.sops.secrets.${name}.path;
  start = nuApplication {
    name = "concord-start";
    runtimeInputs = [pkgs.coreutils];
    file = ./concord-start.nu;
    substitutions = {
      "@stateDir@" = stateDir;
      "@runDir@" = runDir;
      "@base@" = "${base}";
      "@renderer@" = lib.getExe renderer;
      "@check@" = "${check}/bin/concord-check";
      "@concord@" = concord;
      "@dashboardPort@" = toString cfg.dashboardPort;
      "@gpg@" = lib.getExe pkgs.gnupg;
      "@yubikeyPub@" = "${shared + "/yubikey.pub"}";
      "@seeds@" = builtins.toJSON (lib.mapAttrs (_: seed: "${seed}") seeds);
      "@credentials@" = builtins.toJSON (
        ["--subscription-file" (secretPath subscription)]
        ++ lib.concatMap (cred: [cred.flag (secretPath cred.name)]) credentials
      );
    };
  };
in {
  options.services.macmini-concord = {
    enable = lib.mkEnableOption "the Mac mini's local Concord proxy, instead of mihomo";
    dashboardPort = lib.mkOption {
      type = lib.types.port;
      default = 9091;
      description = "Loopback port of the static dashboard server (Concord never serves external-ui).";
    };
    extra = extra.options;
    profile = lib.mkOption {
      type = lib.types.attrs;
      default = {};
      description = "Keys merged over the shared base profile before rendering, for this core only. Prefer the typed options in extra.";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = !config.services.macmini-mihomo.enable;
        message = "services.macmini-concord and services.macmini-mihomo use the same ports and TUN; enable only one.";
      }
    ];

    sops = {
      age.sshKeyPaths = ["/etc/ssh/ssh_host_ed25519_key"];
      gnupg.sshKeyPaths = [];
      secrets = lib.genAttrs ([subscription] ++ map (cred: cred.name) credentials) (_: {
        sopsFile = secretFiles.shared.nodes;
        format = "yaml";
        group = "wheel";
        mode = "0400";
      });
    };

    # Same resolver setup as mihomo.nix; verify scoped/mDNS resolvers (notably Tailscale) before leaving it enabled.
    networking = {
      knownNetworkServices = ["Ethernet" "Wi-Fi"];
      dns = ["223.5.5.5" "119.29.29.29"];
    };

    # metacubexd and zashboard as plain files on loopback; they talk to the controller on 127.0.0.1:9090.
    launchd.daemons.concord-dashboard.serviceConfig = {
      Label = "org.nixos.concord-dashboard";
      ProgramArguments = [(lib.getExe pkgs.static-web-server)];
      EnvironmentVariables = {
        SERVER_HOST = "127.0.0.1";
        SERVER_PORT = toString cfg.dashboardPort;
        SERVER_ROOT = "${pkgs.metacubexd}";
        SERVER_FALLBACK_PAGE = "${pkgs.metacubexd}/index.html";
        SERVER_LOG_LEVEL = "warn";
      };
      UserName = "nobody";
      GroupName = "nobody";
      RunAtLoad = true;
      KeepAlive = true;
      ThrottleInterval = 30;
      StandardOutPath = "/dev/null";
      StandardErrorPath = "/dev/null";
    };

    launchd.daemons.concord.serviceConfig = {
      Label = "org.nixos.concord";
      ProgramArguments = [(lib.getExe start)];
      UserName = "root";
      GroupName = "wheel";
      RunAtLoad = true;
      KeepAlive = true;
      ThrottleInterval = 30;
      Umask = 63; # 077, in decimal for launchd's plist integer
      HardResourceLimits.Core = 0;
      # The wrapper records bounded, credential-free startup diagnostics in
      # /var/lib/mihomo/startup.log. Do not persist raw proxy output.
      StandardOutPath = "/dev/null";
      StandardErrorPath = "/dev/null";
    };
  };
}
