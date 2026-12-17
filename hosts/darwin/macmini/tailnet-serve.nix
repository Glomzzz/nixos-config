# Publishes services on the Mac mini's tailnet name through its own tailscaled (docs/tailnet-serve.md).
# The options are in modules/shared/tailnet-serve/options.nix. nix-darwin's tailscale module has no
# operator or serve option, so one launchd job sets the operator and applies the entries.
{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.services.tailnet-serve;
  nuApplication = import ../../../modules/home/shell/nu-application.nix {
    inherit pkgs;
    nushell = pkgs.nushell;
  };
  apply = nuApplication {
    name = "tailnet-serve-apply";
    runtimeInputs = [pkgs.coreutils];
    file = ../../../modules/shared/tailnet-serve/apply.nu;
  };
  manifest = pkgs.writeText "tailnet-serve.json" (builtins.toJSON {
    inherit (cfg) rebuildAll;
    entries = lib.mapAttrsToList (name: entry: {inherit name;} // {inherit (entry) kind port target;}) cfg.entries;
  });
in {
  config = lib.mkIf config.services.tailscale.enable {
    launchd.daemons.tailnet-serve.serviceConfig = {
      Label = "org.nixos.tailnet-serve";
      ProgramArguments =
        [
          (lib.getExe apply)
          "--tailscale"
          (lib.getExe config.services.tailscale.package)
          "--manifest"
          "${manifest}"
          "--state"
          "/var/lib/tailnet-serve/managed.json"
        ]
        ++ lib.optionals (cfg.operator != null) ["--operator" cfg.operator];
      UserName = "root";
      GroupName = "wheel";
      RunAtLoad = true;
      # Run again when it fails (tailscaled not up or not logged in yet), not after it succeeds.
      KeepAlive.SuccessfulExit = false;
      ThrottleInterval = 30;
      Umask = 63; # 077, in decimal for launchd's plist integer
      StandardOutPath = "/var/log/tailnet-serve.log";
      StandardErrorPath = "/var/log/tailnet-serve.log";
    };
  };
}
