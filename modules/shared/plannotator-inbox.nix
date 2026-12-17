# Options for the Plannotator Inbox that the NixOS wrapper (modules/services/home/plannotator-inbox.nix,
# the laptop's user units) and the nix-darwin wrapper (hosts/darwin/macmini/plannotator-inbox.nix, launchd
# agents) both read: the LAN port it is published on, and the Host names it answers to.
{
  config,
  lib,
  ...
}: let
  cfg = config.services.plannotator-inbox;
in {
  options.services.plannotator-inbox = {
    lanPort = lib.mkOption {
      type = lib.types.port;
      default = 34802;
      description = "The port the loopback Inbox is published on, on every address. Firewalls open it for the tailnet and the approved home LAN.";
    };

    extraAllowedHosts = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [];
      example = ["100.64.0.1"];
      description = "Extra Host names, or .suffix patterns, the Inbox answers on, such as this machine's tailnet IPv4 address when the Inbox is opened by address instead of by name. The list matches exact names and .suffix patterns, not address ranges.";
    };

    allowedHosts = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      readOnly = true;
      description = "Every Host header the Inbox accepts: this machine's own names, the tailnet domain, then extraAllowedHosts.";
    };
  };

  config.services.plannotator-inbox.allowedHosts =
    [
      config.networking.hostName # MagicDNS short name
      "${config.networking.hostName}.local" # mDNS on the home LAN
      ".ts.net" # MagicDNS full name
    ]
    ++ cfg.extraAllowedHosts;
}
