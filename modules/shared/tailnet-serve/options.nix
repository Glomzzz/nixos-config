# Options for publishing local services on the tailnet through the host's own tailscaled
# ("tailscale serve"), shared by NixOS (modules/nixos/services/tailnet-serve.nix) and nix-darwin
# (modules/darwin/tailnet-serve.nix). docs/tailnet-serve.md has the model.
{
  config,
  lib,
  username,
  ...
}:
let
  cfg = config.services.tailnet-serve;
  keys = lib.mapAttrsToList (_: entry: "${entry.kind}:${toString entry.port}") cfg.entries;
in
{
  options.services.tailnet-serve = {
    entries = lib.mkOption {
      default = { };
      description = ''
        Services this host publishes on its tailnet name (for example geekpro.<tailnet>.ts.net), told apart
        by port. An entry is identified by its kind and port. Only entries declared here are managed: ones
        added by hand with the tailscale CLI are left alone, and an entry removed from this set is turned
        off at the next apply (its kind and port are remembered in /var/lib/tailnet-serve/managed.json).
        If a declared kind and port is already set by hand, the declaration replaces it and the apply says so.
      '';
      example = lib.literalExpression ''
        {
          dashboard = {
            port = 443;
            target = "http://127.0.0.1:9091";
          };
          ssh-alt = {
            kind = "tcp";
            port = 2222;
            target = "tcp://127.0.0.1:22";
          };
        }
      '';
      type = lib.types.attrsOf (
        lib.types.submodule {
          options = {
            kind = lib.mkOption {
              type = lib.types.enum [
                "https"
                "http"
                "tcp"
                "tls-terminated-tcp"
              ];
              default = "https";
              description = "How the port is served: tailscale serve --<kind>=<port>.";
            };
            port = lib.mkOption {
              type = lib.types.port;
              description = "The tailnet-side port.";
            };
            target = lib.mkOption {
              type = lib.types.str;
              description = "What the port forwards to, as the tailscale CLI takes it: a local port, localhost:3000, or a full URL such as http://127.0.0.1:3000 or tcp://127.0.0.1:22.";
            };
          };
        }
      );
    };

    rebuildAll = lib.mkEnableOption "resetting the whole node-level serve configuration before every apply, so that only the declared entries exist and nothing set by hand survives";

    operator = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = username;
      description = ''
        The user allowed to run tailscale serve (and the other tailscale commands) without root, as
        tailscale set --operator. Null leaves the operator alone.
      '';
    };
  };

  config.assertions = [
    {
      assertion = lib.length keys == lib.length (lib.unique keys);
      message = "services.tailnet-serve.entries: two entries use the same kind and port (${lib.concatStringsSep ", " keys}).";
    }
  ];
}
