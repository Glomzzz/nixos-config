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

    # z and zi jump to directories by frecency. Home Manager writes the nushell hook (zoxide init nushell) into the
    # generated config.nu; the shell config itself is still dotfiles/nushell. The bash, zsh and fish hooks only
    # apply where Home Manager manages those shells.
    zoxide = {
      enable = true;
      enableNushellIntegration = true;
    };

    btop.enable = true;
    eza.enable = true;
    jq.enable = true;
    aria2.enable = true;

    skim = {
      enable = true;
      defaultCommand = "rg --files --hidden";
      changeDirWidgetOptions = [
        "--preview 'eza --icons --git --color always -T -L 3 {} | head -200'"
        "--exact"
      ];
    };
  };
}
