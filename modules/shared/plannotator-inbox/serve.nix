# The command both service wrappers run for the Inbox: `plannotator inbox --no-open`, with Codex
# pointed at ChatGPT for the app-server processes the Inbox starts.
{ lib, pkgs }:
let
  codex = pkgs.writeNuApplication {
    name = "codex";
    file = ./codex-shim.nu;
    substitutions."@codex@" = lib.getExe pkgs.codex;
  };
in
pkgs.writeNuApplication {
  name = "plannotator-inbox-serve";
  file = ./serve.nu;
  substitutions = {
    "@shimDir@" = "${codex}/bin";
    "@plannotator@" = lib.getExe pkgs.plannotator;
  };
}
