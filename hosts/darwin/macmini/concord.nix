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
  # The renderer, the rule lists, the secret names and the profile are the same as on NixOS.
  common = import ../../../modules/shared/mihomo/common.nix {inherit lib pkgs;};
  # Shared with mihomo: the clash secret and the encrypted node cache outlive a core switch.
  inherit (common) nuApplication stateDir seeds renderer;
  runDir = "/var/run/concord";
  concord = lib.getExe pkgs.concord;
  extra = common.concordExtra;
  base = common.concordBaseFile {
    base = common.base "darwin";
    extra = cfg.extra;
    profile = cfg.profile;
  };
  check = common.concordCheck;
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
      "@yubikeyPub@" = "${common.yubikeyPub}";
      "@gpgRecipient@" = common.gpgRecipient;
      "@seeds@" = builtins.toJSON (lib.mapAttrs (_: seed: "${seed}") seeds);
      "@credentials@" = builtins.toJSON (common.secretFileArgs secretPath);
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
      secrets = lib.genAttrs common.nodeSecretNames (_: {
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
