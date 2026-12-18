{ pkgs, ... }: {
  # foot's config is a plain file, dotfiles/foot/foot.ini, linked from the repo
  # in modules/home/dotfiles/default.nix. Nix only installs foot.
  home.packages = [ pkgs.foot ];
}
