{
  config,
  pkgs,
  ...
}: let
  # The settings, functions, and motion keys live in dotfiles/fish and are read from the repo, so an
  # edit there takes effect in a new shell without a rebuild. This module installs fish and the
  # carapace integration.
  repo = "${config.home.homeDirectory}/nixos-config/dotfiles/fish";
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

  # Carapace provides structured argument completion for a broad command set;
  # commands outside that set retain Fish's native and generated completions.
  programs.carapace = {
    enable = true;
    enableFishIntegration = true;
    enableNushellIntegration = true;
    enableBashIntegration = false;
    enableZshIntegration = false;
    environment.CARAPACE_MATCH = true;
  };
}
