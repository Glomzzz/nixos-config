# Linux-only dotfiles links (foot, fuzzel, waybar, swaync, swaylock, celluloid, niri) and the
# login-time pi credential render. The render reads the document sops-nix installs
# (/run/secrets/pi/apikey.json, modules/shared/sops-pi.nix), so it needs no YubiKey and writes only
# to $XDG_RUNTIME_DIR; the agent directory links (./default.nix) point there. The Mac runs the same
# script from a launchd agent (hosts/darwin/macmini/pi-render-secrets.nix).
{
  config,
  lib,
  pkgs,
  ...
}: let
  repo = "${config.home.homeDirectory}/nixos-config/dotfiles";
  nuApplication = import ../shell/nu-application.nix {
    inherit pkgs;
    nushell = config.programs.nushell.package;
  };
  renderPi = nuApplication {
    name = "pi-render-secrets";
    runtimeInputs = [pkgs.coreutils];
    file = ../../../scripts/pi-render-secrets.nu;
  };
in {
  systemd.user.services.pi-render-secrets = {
    Unit = {
      Description = "Render pi credentials from nixos-secrets and link them into the agent directory";
      PartOf = ["graphical-session.target"];
      After = ["graphical-session.target"];
    };
    Service = {
      Type = "oneshot";
      RemainAfterExit = true;
      Environment = [
        "PI_SECRETS_FILE=/run/secrets/pi/apikey.json"
        "PI_AGENT_DIR=${repo}/pi/agent"
      ];
      ExecStart = "${renderPi}/bin/pi-render-secrets";
    };
    Install.WantedBy = ["graphical-session.target"];
  };

  xdg.configFile."foot/foot.ini" = {
    source = config.lib.file.mkOutOfStoreSymlink "${repo}/foot/foot.ini";
    force = true;
  };

  xdg.configFile."fuzzel/fuzzel.ini" = {
    source = config.lib.file.mkOutOfStoreSymlink "${repo}/fuzzel/fuzzel.ini";
    force = true;
  };

  xdg.configFile."waybar/style.css" = {
    source = config.lib.file.mkOutOfStoreSymlink "${repo}/waybar/style.css";
    force = true;
  };

  xdg.configFile."swaync/style.css" = {
    source = config.lib.file.mkOutOfStoreSymlink "${repo}/swaync/style.css";
    force = true;
  };

  xdg.configFile."celluloid/mpv.conf" = {
    source = config.lib.file.mkOutOfStoreSymlink "${repo}/celluloid/mpv.conf";
    force = true;
  };

  xdg.configFile."swaync/config.json" = {
    source = lib.mkForce (config.lib.file.mkOutOfStoreSymlink "${repo}/swaync/config.json");
    force = true;
  };

  xdg.configFile."swaylock/config" = {
    source = lib.mkForce (config.lib.file.mkOutOfStoreSymlink "${repo}/swaylock/config");
    force = true;
  };

  xdg.configFile."waybar/config" = {
    source = lib.mkForce (config.lib.file.mkOutOfStoreSymlink "${repo}/waybar/config");
    force = true;
  };

  xdg.configFile."waybar/power-menu.xml" = {
    source = config.lib.file.mkOutOfStoreSymlink "${repo}/waybar/power-menu.xml";
    force = true;
  };

  # niri-flake writes its own copy from programs.niri.settings, which is unset here,
  # so its entry is disabled. Force this link to be the only definition of the file.
  xdg.configFile."niri/config.kdl" = {
    enable = lib.mkForce true;
    source = lib.mkForce (config.lib.file.mkOutOfStoreSymlink "${repo}/niri/config.kdl");
    force = true;
  };
}
