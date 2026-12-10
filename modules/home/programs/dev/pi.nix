# pi-lsp for the pi coding agent: patched local package (pkgs/pi-lsp.nix), listed in
# dotfiles/pi/agent/settings.json. `force` replaces a GC-rooted `nix build --out-link` made
# at the same path before the first switch.
{pkgs, ...}: {
  home.packages = [pkgs.rtk];

  xdg.dataFile."pi/packages/pi-lsp" = {
    source = pkgs.pi-lsp;
    force = true;
  };
}
