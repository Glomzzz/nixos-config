# Linux-only dotfiles links (foot, fuzzel, waybar, swaync, hyprlock, celluloid, niri) and the
# shared Pi and Codex renderer. The render reads the document sops-nix installs
# (/run/secrets/pi/apikey.json, modules/shared/sops-pi.nix), so it needs no YubiKey and writes only
# to $XDG_RUNTIME_DIR; the agent directory links (./default.nix) point there. The Mac runs the same
# script from a launchd agent (modules/darwin/pi-render-secrets.nix).
{
  config,
  lib,
  pkgs,
  ...
}:
let
  repo = "${config.home.homeDirectory}/nixos-config/dotfiles";
  renderPi = pkgs.writeNuApplication {
    name = "pi-render-secrets";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.codex
    ];
    file = ../../shared/pi-render-secrets.nu;
  };
in
{
  systemd.user.paths.pi-render-secrets = {
    Unit.Description = "Refresh Pi and Codex when their templates change";
    Path.PathChanged = [
      "${repo}/shared/models.json.tmpl"
      "${repo}/codex/profile.toml.tmpl"
    ];
    Install.WantedBy = [ "graphical-session.target" ];
  };

  systemd.user.services.pi-render-secrets = {
    Unit = {
      Description = "Render Pi credentials and shared Pi and Codex models";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
    };
    Service = {
      Type = "oneshot";
      Environment = [
        "PI_SECRETS_FILE=/run/secrets/pi/apikey.json"
        "PI_AGENT_DIR=${repo}/pi/agent"
        "CODEX_DIR=${repo}/codex"
      ];
      ExecStart = "${renderPi}/bin/pi-render-secrets";
    };
    Install.WantedBy = [ "graphical-session.target" ];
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

  xdg.configFile."hypr/hyprlock.conf" = {
    source = config.lib.file.mkOutOfStoreSymlink "${repo}/hyprlock/hyprlock.conf";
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

  xdg.configFile."niri/config.kdl" = {
    source = config.lib.file.mkOutOfStoreSymlink "${repo}/niri/config.kdl";
    force = true;
  };
}
