{ config, lib, pkgs, ... }:
let
  cfg = config.services.motion-remap;
  policy = import ../../../pkgs/motion-remap/policy.nix { inherit pkgs; inherit (cfg) gtkBoundaries; };
in {
  options.services.motion-remap = {
    enable = lib.mkEnableOption "the graphical session motion-remap focus helper";
    gtkBoundaries = lib.mkEnableOption "boundary actions in the dedicated GTK fixture during the pilot";
    workerUid = lib.mkOption {
      type = lib.types.ints.positive;
      default = 455;
      description = "UID of the matching NixOS motion-remap worker account.";
    };
  };

  config = lib.mkIf cfg.enable {
    xdg.configFile."kitty/motion-remap.conf".text = ''
      watcher ${../../../dotfiles/motion/kitty-focus.py}
    '';
    systemd.user.services.motion-remap-focus = {
      Unit = {
        Description = "Motion remap focus helper";
        PartOf = ["graphical-session.target"];
        After = ["graphical-session-pre.target"];
      };
      Service = {
        ExecStart = "${pkgs.motion-remap}/bin/motion-focus-probe %t ${policy}/remap.toml ${toString cfg.workerUid}";
        RuntimeDirectory = "motion-remap";
        RuntimeDirectoryMode = "0700";
        LimitCORE = 0;
        NoNewPrivileges = true;
      };
      Install.WantedBy = ["graphical-session.target"];
    };
  };
}
