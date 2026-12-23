# Settings that programs rewrite themselves (Plannotator, pi) and the global AGENTS.md files: the checkout holds only
# the shared part, and each host's own file is merged from it at activation. See docs/dotfiles.md.
{ lib, pkgs, ... }:
let
  dotfiles-sync = pkgs.writeNuApplication {
    name = "dotfiles-sync";
    runtimeInputs = [ pkgs.coreutils ];
    file = ./sync.nu;
  };
in
{
  home.packages = [ dotfiles-sync ];

  # After the Codex move, so it never finds a generated file in its way, and before Home Manager removes the
  # link an earlier generation made to Plannotator's config.json, so its content becomes the local file.
  home.activation.dotfilesSync =
    lib.hm.dag.entryBetween [ "checkLinkTargets" ] [ "migrateCodexHome" ]
      ''
        run ${dotfiles-sync}/bin/dotfiles-sync apply
      '';
}
