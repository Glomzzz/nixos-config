# Enabled separately after the Mac is a recipient of shared/nodes.yaml.
{
  config,
  lib,
  pkgs,
  secretFiles,
  ...
}: let
  cfg = config.services.macmini-mihomo;
  shared = ../../../modules/shared/mihomo;
  stateDir = "/var/lib/mihomo";
  runDir = "/var/run/mihomo";
  mihomo = lib.getExe pkgs.mihomo;
  nuApplication = import ../../../modules/home/shell/nu-application.nix {
    inherit pkgs;
    nushell = pkgs.nushell;
  };
  base = pkgs.writeText "mihomo-base.json" (builtins.toJSON (import (shared + "/base.nix") {
    dashboard = pkgs.metacubexd;
    platform = "darwin";
  }));
  seeds = import (shared + "/rulesets.nix") {inherit pkgs;};
  renderer = nuApplication {
    name = "mihomo-render";
    runtimeInputs = [pkgs.coreutils];
    file = shared + "/render.nu";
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
    name = "mihomo-start";
    runtimeInputs = [pkgs.coreutils];
    file = ./mihomo-start.nu;
    substitutions = {
      "@stateDir@" = stateDir;
      "@runDir@" = runDir;
      "@base@" = "${base}";
      "@renderer@" = lib.getExe renderer;
      "@mihomo@" = mihomo;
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
  options.services.macmini-mihomo.enable = lib.mkEnableOption "the Mac mini's local mihomo proxy";

  config = lib.mkIf cfg.enable {
    # cloudflared.nix already imports the Darwin sops module. Keep the per-secret
    # source explicit so mihomo and cloudflared can use different documents.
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

    # Public IPv4 resolvers go through the TUN while it is up; unlike the router's
    # IP they are not excluded from its routes. Verify that scoped/mDNS resolvers
    # (notably Tailscale) are still reachable before leaving this enabled.
    networking = {
      knownNetworkServices = ["Ethernet" "Wi-Fi"];
      dns = ["223.5.5.5" "119.29.29.29"];
    };

    launchd.daemons.mihomo.serviceConfig = {
      Label = "org.nixos.mihomo";
      ProgramArguments = [(lib.getExe start)];
      EnvironmentVariables.SAFE_PATHS = "${pkgs.metacubexd}";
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
