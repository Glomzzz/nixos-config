# Concord features that mihomo does not have, as opt-in options. Everything defaults to off: the migration itself
# changes no behaviour (plans/concord-migration.md), and each switch below only adds keys to the profile that
# `concord -t` then checks at every start. Used by the NixOS module and the Mac mini's.
{ lib }:
let
  inherit (lib) mkOption mkEnableOption types;
in
{
  options = {
    mitm = {
      enable = mkEnableOption "HTTPS MITM, script and rewrite engine for the hostnames below (the CA must be generated and trusted by the clients it decrypts for)";
      hostname = mkOption {
        type = types.listOf types.str;
        default = [ ];
        description = "Hostnames MITM decrypts, in Surge's syntax (wildcards allowed). Nothing else is decrypted.";
      };
      modules = mkOption {
        type = types.listOf types.attrs;
        default = [ ];
        example = [
          {
            name = "demo";
            text = "#!name=demo\n[Rewrite]\n^https://example.com/a reject-200";
          }
        ];
        description = "Surge, Loon, Quantumult X or Stash modules, each with a name and either text or a path inside the MITM directory (mitm.modules).";
      };
    };
    congestionController = mkOption {
      type = types.nullOr (
        types.enum [
          "cubic"
          "reno"
          "bbr"
        ]
      );
      default = null;
      description = "TCP congestion control of Concord's own TUN stack (tun.congestion-controller); null keeps its default, cubic.";
    };
    listeners = mkOption {
      type = types.listOf types.attrs;
      default = [ ];
      description = "Extra listeners appended to the base ones, including server inbounds (shadowsocks, vmess, tuic, anytls, ...).";
    };
    memoryWatchdog = {
      enable = mkEnableOption "the process memory watchdog, which closes connections under memory pressure";
      limitMiB = mkOption {
        type = types.nullOr types.ints.positive;
        default = null;
        description = "Process memory limit in MiB; null lets the watchdog use its own estimate.";
      };
    };
  };

  # The profile keys the enabled options add to `base`.
  extend =
    base: cfg:
    let
      withMitm = lib.optionalAttrs cfg.mitm.enable {
        mitm = {
          enable = true;
        }
        // lib.optionalAttrs (cfg.mitm.hostname != [ ]) { inherit (cfg.mitm) hostname; }
        // lib.optionalAttrs (cfg.mitm.modules != [ ]) { inherit (cfg.mitm) modules; };
      };
      withTun = lib.optionalAttrs (cfg.congestionController != null) {
        tun = (base.tun or { }) // {
          "congestion-controller" = cfg.congestionController;
        };
      };
      withListeners = lib.optionalAttrs (cfg.listeners != [ ]) {
        listeners = (base.listeners or [ ]) ++ cfg.listeners;
      };
      withWatchdog = lib.optionalAttrs cfg.memoryWatchdog.enable (
        {
          "memory-watchdog" = true;
        }
        // lib.optionalAttrs (cfg.memoryWatchdog.limitMiB != null) {
          "memory-limit" = cfg.memoryWatchdog.limitMiB * 1048576;
        }
      );
    in
    base // withMitm // withTun // withListeners // withWatchdog;
}
