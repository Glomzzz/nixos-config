# The overlay a target repository exports, which default.nix and discover.nix both evaluate through. It is
# overlays.default when the flake exports it (rust-overlay plus the packages under pkgs/, which pkgs/by-name/jj-bond/package.nix
# needs), else the only overlay the flake exports.
{repo}: let
  flake = builtins.getFlake ("git+file://" + repo);
  overlays = flake.overlays or {};
  names = builtins.attrNames overlays;
in
  if overlays ? default
  then overlays.default
  else if builtins.length names == 1
  then overlays.${builtins.head names}
  else throw "update-pkgs: ${repo} must export overlays.default or exactly one overlay"
