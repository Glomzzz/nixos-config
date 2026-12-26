# The overlays of this repository, composed in one place.
#
# `default` is what the flake exports as overlays.default for other flakes: rust-bin, the Nushell script builder
# and the packages under pkgs/. `hosts` is what this repository's own machines apply: the same, plus the builds
# and overrides that only make sense there (the interactive nushell and host package overrides).
# It takes the host's system.
# modules/shared/overlays.nix applies it on NixOS and on nix-darwin.
{ inputs }:
let
  packages = [
    # Provides rust-bin, used by pkgs/by-name/jj-bond/package.nix for a current stable rustc.
    inputs.rust-overlay.overlays.default
    (import ./write-nu-application.nix)
    (import ../pkgs)
  ];
in
{
  default = inputs.nixpkgs.lib.composeManyExtensions packages;
  hosts =
    system:
    packages
    ++ [
      (import ./nushell { inherit inputs system; })
      (import ./antigravity-hub.nix)
      (import ./anydesk.nix)
      (import ./howdy.nix)
      (import ./tailscale.nix)
      (import ./yubikey-touch-detector)
    ];
}
