# pi-lsp for the pi coding agent: patched local package (pkgs/by-name/pi-lsp/package.nix), listed in
# dotfiles/pi/agent/settings.shared.json. `force` replaces a GC-rooted `nix build --out-link` made
# at the same path before the first switch.
{ pkgs, ... }: {
  xdg.dataFile."pi/packages/pi-lsp" = {
    source = pkgs.pi-lsp;
    force = true;
  };
}
