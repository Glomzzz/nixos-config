_: {
  programs = {
    nushell.commandCompletions = {
      bat.nuScripts = "use";
      eza.nuScripts = "use";
    };
    # x, xa, xl, xla, xt and xta: eza listings and trees.
    nushell.nuScriptsModules = [ "aliases/eza/eza-aliases.nu" ];

    # The tmux config is dotfiles/tmux/tmux.conf, linked from the repo in
    # modules/home/dotfiles/default.nix. Nix only installs tmux.
    tmux.enable = true;

    # The Zellij config is dotfiles/zellij/, linked from the repo in modules/home/dotfiles/default.nix.
    # Nix only installs zellij (nixpkgs' build, which is the newest upstream release). Zellij builds on
    # macOS, so it stays in this shared list.
    zellij.enable = true;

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
