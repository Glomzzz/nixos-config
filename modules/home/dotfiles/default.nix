# Declares the dotfiles links and the login-time credential render.
# Targets are out-of-store symlinks into the repo working tree, so editing a tracked
# file takes effect without a rebuild. The render needs the YubiKey (saved PIN, touch per
# decrypt) and writes only to $XDG_RUNTIME_DIR; the agent directory links point there.
#
# Activation: `force` replaces the symlinks made by hand (same targets). Credentials and
# the root-owned skills directory are not declared here.
{
  config,
  inputs,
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
    runtimeInputs = [pkgs.sops pkgs.coreutils pkgs.gnupg];
    file = ../../../scripts/pi-render-secrets.nu;
  };
in {
  home.file.".pi/agent" = {
    source = config.lib.file.mkOutOfStoreSymlink "${repo}/pi/agent";
    force = true;
  };

  # Loaded by the nu_scripts dynamic-load hook as the overlay ".nu" (modules/home/shell/nushell.nix).
  home.file.".nu" = {
    source = config.lib.file.mkOutOfStoreSymlink "${repo}/nushell/overlay";
    force = true;
  };

  # The nushell skill from nu_scripts, for pi and pi-fabric (both read ~/.agents/skills). The nu-bash extension
  # (dotfiles/pi/agent/extensions/nu-bash) adds the rules specific to this host.
  home.file.".agents/skills/nushell".source = "${inputs.nu-scripts}/skills/nushell";

  xdg.configFile."cortexkit" = {
    source = config.lib.file.mkOutOfStoreSymlink "${repo}/cortexkit";
    force = true;
  };

  xdg.configFile."emacs" = {
    source = config.lib.file.mkOutOfStoreSymlink "${repo}/emacs";
    force = true;
  };

  # One file, not the directory: the rest of ~/.local/share/plannotator is runtime data.
  home.file.".local/share/plannotator/config.json" = {
    source = config.lib.file.mkOutOfStoreSymlink "${repo}/plannotator/config.json";
    force = true;
  };

  xdg.configFile."kitty/kitty.conf" = {
    source = config.lib.file.mkOutOfStoreSymlink "${repo}/kitty/kitty.conf";
    force = true;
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

  # Overrides the same path that programs.starship writes from its settings.
  xdg.configFile."starship.toml" = {
    source = lib.mkForce (config.lib.file.mkOutOfStoreSymlink "${repo}/starship/starship.toml");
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

  xdg.configFile."tmux/tmux.conf" = {
    source = lib.mkForce (config.lib.file.mkOutOfStoreSymlink "${repo}/tmux/tmux.conf");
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

  systemd.user.services.pi-render-secrets = {
    Unit = {
      Description = "Render pi credentials from nixos-secrets and link them into the agent directory";
      PartOf = ["graphical-session.target"];
      After = ["graphical-session.target"];
    };
    Service = {
      Type = "oneshot";
      RemainAfterExit = true;
      Environment = ["PI_AGENT_DIR=${repo}/pi/agent"];
      ExecStart = "${renderPi}/bin/pi-render-secrets";
    };
    Install.WantedBy = ["graphical-session.target"];
  };
}
