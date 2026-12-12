# Renders pi's auth.json and models.json at login from the document sops-nix installs
# (/run/secrets/pi/apikey.json, modules/shared/sops-pi.nix), and links them into the agent directory.
# A nix-darwin launchd user agent rather than a Home Manager one: Home Manager's launchd module reads
# `pkgs` in an option default, and on this host Home Manager builds its own nixpkgs, so naming any
# Home Manager agent recurses. The start interval re-renders after an activation replaced the document.
{
  config,
  pkgs,
  username,
  ...
}: let
  home = config.users.users.${username}.home;
  render =
    (import ../../../modules/home/shell/nu-application.nix {
      inherit pkgs;
      nushell = pkgs.nushell;
    }) {
      name = "pi-render-secrets";
      runtimeInputs = [pkgs.coreutils];
      file = ../../../scripts/pi-render-secrets.nu;
    };
in {
  launchd.user.agents.pi-render-secrets.serviceConfig = {
    ProgramArguments = ["${render}/bin/pi-render-secrets"];
    EnvironmentVariables = {
      HOME = home;
      PI_SECRETS_FILE = "/run/secrets/pi/apikey.json";
      PI_AGENT_DIR = "${home}/nixos-config/dotfiles/pi/agent";
    };
    RunAtLoad = true;
    StartInterval = 300;
    StandardOutPath = "${home}/Library/Logs/pi-render-secrets.log";
    StandardErrorPath = "${home}/Library/Logs/pi-render-secrets.log";
  };
}
