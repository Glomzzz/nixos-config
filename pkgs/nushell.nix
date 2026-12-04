# nushell 0.117.0 with patched reedline (0.53.0) for keep-selection moves. Patches, in order:
# - reedline-keep-selection.patch: MoveLeft/MoveRight/MoveLineUp/MoveLineDown KeepSelection edits (a move that
#   extends an existing selection, or moves plainly when there is none).
# - nushell-keep-selection.patch: nushell's keybinding parser accepts the KeepSelection edit names.
# The patched reedline replaces its vendored copy; the checksums of its files are rewritten so cargo accepts it.
# A nushell upgrade needs these patches regenerated.
{
  lib,
  runCommand,
  patch,
  nuTool,
  nushell,
}: let
  reedlineDir = "source-registry-0/reedline-0.53.0";
  vendor = runCommand "nushell-vendor-patched" {nativeBuildInputs = [patch nuTool];} ''
    cp -rL ${nushell.cargoDeps} $out
    chmod -R u+w $out
    patch -d $out/${reedlineDir} -p1 < ${./nushell/reedline-keep-selection.patch}
    ${nuTool}/bin/nu --no-config-file ${./nushell/rehash.nu} $out/${reedlineDir}
  '';
in
  nushell.overrideAttrs (old: {
    cargoDeps = vendor;
    patches =
      (old.patches or [])
      ++ [
        ./nushell/nushell-keep-selection.patch
      ];
  })
