_: {
  programs = {
    nushell.commandCompletions = {
      bat.nuScripts = "use";
      eza.nuScripts = "use";
    };

    # The tmux config is dotfiles/tmux/tmux.conf, linked from the repo in
    # modules/home/dotfiles/default.nix. Nix only installs tmux.
    tmux.enable = true;

    bat = {
      enable = true;
      config = {
        pager = "less -FR";
      };
    };

    btop.enable = true;
    eza.enable = true;
    jq.enable = true;
    aria2.enable = true;

    skim = {
      enable = true;
      defaultCommand = "rg --files --hidden";
      changeDirWidgetOptions = [
        "--preview 'exa --icons --git --color always -T -L 3 {} | head -200'"
        "--exact"
      ];
    };
  };
}
