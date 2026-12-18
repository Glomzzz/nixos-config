# The Mac mini's local proxy on Concord (plans/concord-migration.md). Off by default; services.concord.enable turns
# it on. It listens on 127.0.0.1:20172 and owns the TUN. The options it shares with NixOS (dashboardPort, extra,
# profile) are in modules/shared/mihomo/concord-options.nix; the rendering and the startup checks are the NixOS ones.
#
# macOS has no tmpfs under /var/run, so, unlike NixOS, Concord's home (which holds a copy of the rendered profile)
# is a root-only directory on disk, as mihomo's rendered config already is.
{
  config,
  lib,
  pkgs,
  secretFiles,
  ...
}:
let
  cfg = config.services.concord;
  # The renderer, the rule lists, the secret names and the profile are the same as on NixOS.
  common = import ../shared/mihomo/common.nix { inherit lib pkgs; };
  # The clash secret and the encrypted node cache are kept in the state directory, as on NixOS.
  inherit (common) stateDir seeds renderer;
  runDir = "/var/run/concord";
  concord = lib.getExe pkgs.concord-proxy;
  base = common.concordBaseFile {
    base = common.base "darwin";
    extra = cfg.extra;
    profile = cfg.profile;
  };
  check = common.concordCheck;
  secretPath = name: config.sops.secrets.${name}.path;
  start = pkgs.writeNuApplication {
    name = "concord-start";
    runtimeInputs = [ pkgs.coreutils ];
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
in
{
  options.services.concord.enable = lib.mkEnableOption "the Mac mini's local Concord proxy";

  config = lib.mkIf cfg.enable {
    sops = {
      secrets = lib.genAttrs common.nodeSecretNames (_: {
        sopsFile = secretFiles.shared.nodes;
        format = "yaml";
        group = "wheel";
        mode = "0400";
      });
    };

    # Public IPv4 resolvers go through the TUN while it is up; unlike the router's IP they are not excluded from its
    # routes. Verify that scoped/mDNS resolvers (notably Tailscale) are still reachable before leaving this enabled.
    networking = {
      knownNetworkServices = [
        "Ethernet"
        "Wi-Fi"
      ];
      dns = [
        "223.5.5.5"
        "119.29.29.29"
      ];
    };

    # metacubexd and zashboard as plain files on loopback; they talk to the controller on 127.0.0.1:9090.
    launchd.daemons.concord-dashboard.serviceConfig = {
      Label = "org.nixos.concord-dashboard";
      ProgramArguments = [ (lib.getExe pkgs.static-web-server) ];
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
      ProgramArguments = [ (lib.getExe start) ];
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
