{ config, ... }:
let
  c = config.xdg.configHome;
  cache = config.xdg.cacheHome;
in
{
  imports = [
    ./kitty.nix
    ./nushell.nix
    ./ssh.nix
    ./starship.nix
    ./system-completions.nix
  ];

  home = {
    sessionVariables = {
      LESSHISTFILE = cache + "/less/history";
      LESSKEY = c + "/less/lesskey";
      TERMINAL = "kitty";
      MANPAGER = "sh -c 'col -bx | bat -l man -p'";
    };

    # Global bin dirs of the package managers declared in modules/home/programs/emacs/langs
    # (bun, pnpm, deno, rustup/cargo). sessionPath is written into env.nu, so it takes effect after a rebuild.
    sessionPath = [
      "${config.home.homeDirectory}/.local/bin"
      "${config.home.homeDirectory}/.cache/.bun/bin"
      "${config.home.homeDirectory}/.cargo/bin"
      "${config.home.homeDirectory}/.local/share/pnpm"
      "${config.home.homeDirectory}/.deno/bin"
    ];
  };
}
