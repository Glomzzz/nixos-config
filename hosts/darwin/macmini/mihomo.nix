# Enabled separately after the Mac is a recipient of shared/nodes.yaml.
{
  config,
  lib,
  pkgs,
  secretFiles,
  ...
}: let
  cfg = config.services.macmini-mihomo;
  # The renderer, the rule lists, the secret names and the profile are the same as on NixOS.
  common = import ../../../modules/shared/mihomo/common.nix {inherit lib pkgs;};
  inherit (common) nuApplication stateDir seeds renderer;
  runDir = "/var/run/mihomo";
  mihomo = lib.getExe pkgs.mihomo;
  base = pkgs.writeText "mihomo-base.json" (builtins.toJSON (common.base "darwin"));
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
      "@yubikeyPub@" = "${common.yubikeyPub}";
      "@gpgRecipient@" = common.gpgRecipient;
      "@seeds@" = builtins.toJSON (lib.mapAttrs (_: seed: "${seed}") seeds);
      "@credentials@" = builtins.toJSON (common.secretFileArgs secretPath);
    };
  };
in {
  options.services.macmini-mihomo.enable = lib.mkEnableOption "the Mac mini's local mihomo proxy";

  config = lib.mkIf cfg.enable {
    # The host key is in modules/shared/sops-host-key.nix. Keep the per-secret source explicit so
    # mihomo and cloudflared can use different documents.
    sops = {
      secrets = lib.genAttrs common.nodeSecretNames (_: {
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
