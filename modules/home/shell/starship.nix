{config, ...}: {
  home.sessionVariables.STARSHIP_CACHE = "${config.xdg.cacheHome}/starship";

  # The prompt config is dotfiles/starship/starship.toml, linked from the repo
  # in modules/home/dotfiles/default.nix. Nix installs starship and its fish hook.
  programs.starship = {
    enable = true;
    enableFishIntegration = true;
    enableNushellIntegration = true;
  };
}
