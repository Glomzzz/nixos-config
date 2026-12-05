# nushell 0.117.0 with patched reedline (0.53.0) for keep-selection moves. Patches, in order:
# - reedline-keep-selection.patch: MoveLeft/MoveRight/MoveLineUp/MoveLineDown KeepSelection edits (a move that
#   extends an existing selection, or moves plainly when there is none).
# - nushell-keep-selection.patch: nushell's keybinding parser accepts the KeepSelection edit names.
# The patched reedline replaces its vendored copy; the checksums of its files are rewritten so cargo accepts it.
# A nushell upgrade needs these patches regenerated.
{
  lib,
  coreutils,
  patch,
  nuTool,
  nushell,
}: let
  reedlineDir = "source-registry-0/reedline-0.53.0";
  # The vendor step is a nushell builder. nuTool is the unpatched nushell from the system nixpkgs
  # (modules/nushell-package.nix), so this adds no cycle with the overlaid nushell.
  mkNuDerivation = import ../lib/mk-nu-derivation.nix {
    inherit lib;
    nushell = nuTool;
    system = nuTool.system;
  };
  vendor = mkNuDerivation {
    name = "nushell-vendor-patched";
    path = [patch coreutils];
    script = ''
      ^cp -rL ${nushell.cargoDeps} $env.out
      ^chmod -R u+w $env.out
      let reedline = ($env.out | path join "${reedlineDir}")
      ^patch -d $reedline -p1 -i ${./nushell/reedline-keep-selection.patch}
      ^${nuTool}/bin/nu --no-config-file ${./nushell/rehash.nu} $reedline
    '';
  };
in
  nushell.overrideAttrs (old: {
    cargoDeps = vendor;
    patches =
      (old.patches or [])
      ++ [
        ./nushell/nushell-keep-selection.patch
      ];
  })
