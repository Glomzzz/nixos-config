# The options of the Concord proxy core that NixOS (modules/nixos/services/concord.nix) and nix-darwin
# (modules/darwin/concord.nix) both have. The service around the core, and the options only one platform has, are
# in those files.
{ lib, ... }:
let
  extra = import ./concord-extra.nix { inherit lib; };
in
{
  options.services.concord = {
    dashboardPort = lib.mkOption {
      type = lib.types.port;
      default = 9091;
      description = ''
        Loopback port of the static dashboard server. Concord never serves external-ui, so metacubexd and zashboard are
        served from here and talk to the controller on 127.0.0.1:9090 (backend URL entered once in the dashboard).
      '';
    };
    extra = extra.options;
    profile = lib.mkOption {
      type = lib.types.attrs;
      default = { };
      description = "Keys merged over the shared base profile before rendering, for this core only. Prefer the typed options in extra.";
    };
  };
}
