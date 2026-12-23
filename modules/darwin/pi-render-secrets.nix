# Render Pi credentials and both clients' models at login and on template changes.
# A nix-darwin launchd user agent rather than a Home Manager one: Home Manager's launchd module reads
# `pkgs` in an option default, and on this host Home Manager builds its own nixpkgs, so naming any
# Home Manager agent recurses. The start interval re-renders after an activation replaced the document.
{
  config,
  pkgs,
  username,
  ...
}:
let
  home = config.users.users.${username}.home;
  render = pkgs.writeNuApplication {
    name = "pi-render-secrets";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.codex
    ];
    file = ../shared/pi-render-secrets.nu;
  };
in
{
  launchd.user.agents.pi-render-secrets.serviceConfig = {
    ProgramArguments = [
      "${render}/bin/pi-render-secrets"
      "${home}/.local/state/pi"
    ];
    WatchPaths = [
      "${home}/nixos-config/dotfiles/shared/models.json.tmpl"
      "${home}/nixos-config/dotfiles/codex/profile.toml.tmpl"
    ];
    EnvironmentVariables = {
      HOME = home;
      PI_SECRETS_FILE = "/run/secrets/pi/apikey.json";
      PI_AGENT_DIR = "${home}/nixos-config/dotfiles/pi/agent";
      CODEX_DIR = "${home}/nixos-config/dotfiles/codex";
    };
    RunAtLoad = true;
    StartInterval = 300;
    StandardOutPath = "${home}/Library/Logs/pi-render-secrets.log";
    StandardErrorPath = "${home}/Library/Logs/pi-render-secrets.log";
  };
}
