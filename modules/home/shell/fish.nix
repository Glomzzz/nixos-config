{
  config,
  lib,
  pkgs,
  ...
}: let
  # The settings live in dotfiles/fish (docs/dotfiles.md). This module installs fish,
  # links those files, and generates the motion keys from dotfiles/motion/keys.json.
  repo = "${config.home.homeDirectory}/nixos-config/dotfiles/fish";
  motion = import ./motion-keys.nix {inherit lib;};
  functionFiles = lib.filterAttrs (name: type: type == "regular" && lib.hasSuffix ".fish" name) (builtins.readDir ../../../dotfiles/fish/functions);
in {
  programs.fish = {
    enable = true;
    package = pkgs.fish;
    generateCompletions = true;
    interactiveShellInit = "source ${repo}/config.fish";
    shellInitLast = "source ${repo}/vterm.fish";
    functions.ssh = {
      description = "OpenSSH client with a POSIX SHELL for the remote session";
      wraps = "ssh";
      body = ''
        set --local --export SHELL ${pkgs.runtimeShell}
        command ssh $argv
      '';
    };
  };

  # Each function file is linked, so an edit takes effect without a rebuild.
  xdg.configFile =
    lib.mapAttrs' (name: _: lib.nameValuePair "fish/functions/${name}" {
      source = config.lib.file.mkOutOfStoreSymlink "${repo}/functions/${name}";
    })
    functionFiles
    // {
      # Generated from dotfiles/motion/keys.json, so a change to the keys needs a rebuild.
      "fish/motion-keys.fish".text = motion.fishBinds + "\n";
    };

  # Carapace provides structured argument completion for a broad command set;
  # commands outside that set retain Fish's native and generated completions.
  programs.carapace = {
    enable = true;
    enableFishIntegration = true;
    enableBashIntegration = false;
    enableZshIntegration = false;
    environment.CARAPACE_MATCH = true;
  };
}
