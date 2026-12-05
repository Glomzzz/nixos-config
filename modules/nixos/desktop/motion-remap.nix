{ config, lib, pkgs, ... }:
let
  cfg = config.services.motion-remap;
  worker = "motion-remap";
  keyboardGroup = "motion-remap-keyboard";
  policy = import ../../../pkgs/motion-remap/policy.nix { inherit pkgs; inherit (cfg) gtkBoundaries; };
  safeId = value: builtins.match "[A-Za-z0-9_.:+-]+" value != null;
  account = config.users.users.${cfg.sessionUser};
in {
  options.services.motion-remap = {
    enable = lib.mkEnableOption "the manually armed motion-remap worker";
    sessionUser = lib.mkOption {
      type = lib.types.str;
      description = "Desktop account whose active local Wayland session may send leases. This account must have a declared UID.";
    };
    keyboardPath = lib.mkOption {
      type = lib.types.str;
      description = "Exact udev ID_PATH of the approved event keyboard on seat0.";
    };
    gtkBoundaries = lib.mkEnableOption "boundary actions in the dedicated GTK fixture during the pilot";
    workerUid = lib.mkOption {
      type = lib.types.ints.positive;
      default = 455;
      description = "UID of the dedicated input worker account.";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      { assertion = safeId cfg.keyboardPath; message = "motion-remap requires an exact keyboard ID_PATH."; }
      {
        assertion = builtins.hasAttr cfg.sessionUser config.users.users && account.isNormalUser && account.uid != null && account.uid > 0 && account.uid != cfg.workerUid;
        message = "motion-remap requires a desktop account with an explicit UID different from its input worker.";
      }
    ];
    hardware.uinput.enable = true;
    users.groups.${worker} = {};
    users.groups.${keyboardGroup} = {};
    users.users.${worker} = {
      isSystemUser = true;
      uid = cfg.workerUid;
      group = worker;
      extraGroups = [keyboardGroup "uinput"];
    };
    # The group can traverse the directory and connect to the socket. The
    # session account owns the directory and its setgid bit assigns the group.
    systemd.tmpfiles.rules = ["d /run/motion-remap-session 2750 ${cfg.sessionUser} ${worker} -"];
    services.udev.extraRules = ''
      # A pre-existing seat ACL can leave its owning-group entry at --- even
      # after hardware.uinput sets the group and mode. Preserve named seat
      # entries and restore the access declared for the uinput group only.
      ACTION!="remove", SUBSYSTEM=="misc", KERNEL=="uinput", RUN+="${lib.getBin pkgs.acl}/bin/setfacl -m g::rw /dev/uinput"
      SUBSYSTEM=="input", KERNEL=="event*", ENV{ID_INPUT_KEYBOARD}=="1", ENV{ID_PATH}=="${cfg.keyboardPath}", ENV{ID_SEAT}=="|seat0", DEVPATH!="/devices/virtual/*", GROUP="${keyboardGroup}", MODE="0660", SYMLINK+="input/motion-remap-keyboard"
    '';

    systemd.services = let
      sandbox = {
        User = worker;
        Group = worker;
        Restart = "no";
        TimeoutStartSec = "6s";
        TimeoutStopSec = "1s";
        LimitCORE = 0;
        NoNewPrivileges = true;
        DevicePolicy = "closed";
        DeviceAllow = ["/dev/input/motion-remap-keyboard r" "/dev/uinput rw"];
        RestrictAddressFamilies = ["AF_UNIX"];
        PrivateNetwork = true;
        ProtectSystem = "strict";
        ProtectHome = true;
        ProtectKernelTunables = true;
        ProtectKernelModules = true;
        ProtectControlGroups = true;
        RestrictSUIDSGID = true;
        UMask = "0077";
      };
      command = "${pkgs.motion-remap}/bin/motion-input-worker ${policy}/remap.toml ${policy}/keys.json ${toString account.uid} seat0";
      dependencies = ["systemd-logind.service" "systemd-tmpfiles-setup.service"];
    in {
      motion-remap = {
        description = "Motion remap for the approved keyboard";
        after = dependencies;
        serviceConfig = sandbox // {
          ExecStart = command;
          Type = "notify";
          NotifyAccess = "main";
          WatchdogSec = "1s";
          WatchdogSignal = "SIGKILL";
        };
      };
      motion-remap-check = {
        description = "Motion remap readiness check without a keyboard grab";
        after = dependencies;
        serviceConfig = sandbox // {
          ExecStart = "${command} --check-ready";
          Type = "oneshot";
        };
      };
    };
  };
}
