# ~/.codex is dotfiles/codex in the checkout, like ~/.pi/agent. Its .gitignore tracks only curated
# config. pi-render-secrets links the Sub2API profiles into it (modules/shared/pi-render-secrets.nu).
{
  config,
  lib,
  pkgs,
  ...
}:
let
  target = "${config.home.homeDirectory}/nixos-config/dotfiles/codex";
  migrate = pkgs.writeNuApplication {
    name = "codex-home-migrate";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.codex
    ];
    file = ./codex-migrate.nu;
  };
in
{
  home.activation.migrateCodexHome = lib.hm.dag.entryBefore [ "checkLinkTargets" ] ''
    run ${migrate}/bin/codex-home-migrate "$HOME/.codex" ${lib.escapeShellArg target}
  '';

  home.file.".codex".source = config.lib.file.mkOutOfStoreSymlink target;
}
