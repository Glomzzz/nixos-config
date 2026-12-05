# nushell 0.117.0 with patched reedline (0.53.0) for keep-selection moves. Patches, in order:
# - reedline-keep-selection.patch: MoveLeft/MoveRight/MoveLineUp/MoveLineDown KeepSelection edits (a move that
#   extends an existing selection, or moves plainly when there is none).
# - nushell-keep-selection.patch: nushell's keybinding parser accepts the KeepSelection edit names.
# - *-han-word.patch: opt-in Jieba word edits and their Nu parser entries.
# The patched reedline replaces its vendored copy; the checksums of its files are rewritten so cargo accepts it.
# A nushell upgrade needs these patches regenerated.
{
  lib,
  coreutils,
  patch,
  nuTool,
  nushell,
  rustPlatform,
  chinese-word-segmentation,
}: let
  reedlineDir = "source-registry-0/reedline-0.53.0";
  dict = "${chinese-word-segmentation}/share/chinese-word-segmentation/dict";
  # The upstream vendor tree already has all the transitive dependencies.
  # Fetch just the added crates, using the checksums in the lock patch.
  lockPatch = ./nushell/nushell-han-lock.patch;
  isPackageLine = line: lib.any (field: lib.hasPrefix "+${field} = " line) ["name" "version" "source" "checksum"];
  lockLine = line: lib.optionalString (lib.hasPrefix "+name = " line) "[[package]]\n" + lib.removePrefix "+" line;
  addedLock = "version = 4\n\n" + lib.concatMapStringsSep "\n" lockLine (
    lib.filter isPackageLine (lib.splitString "\n" (builtins.readFile lockPatch))
  );
  addedCrates = (builtins.fromTOML addedLock).package;
  addedSources = rustPlatform.importCargoLock {lockFileContents = addedLock;};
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
      for entry in [${lib.concatMapStringsSep " " (crate: "'${crate.name}-${crate.version}'") addedCrates}] {
        ^cp -rL ($'${addedSources}/($entry)') ($env.out | path join 'source-registry-0' $entry)
      }
      for file in ['src/enums.rs' 'src/core_editor/mod.rs' 'src/core_editor/editor.rs'] {
        let path = ($reedline | path join $file)
        open --raw $path | str replace -a "\r\n" "\n" | save -f --raw $path
      }
      ^patch -d $reedline -p1 --fuzz=0 -i ${./nushell/reedline-han-word.patch}
      ^cp ${./nushell/reedline-han-word.rs} ($reedline | path join 'src/core_editor/han_word.rs')
      ^patch -d $env.out -p1 --fuzz=0 -i ${lockPatch}
      ^${nuTool}/bin/nu --no-config-file ${./nushell/rehash.nu} $reedline
    '';
  };
in
  nushell.overrideAttrs (old: {
    cargoDeps = vendor;
    NU_HAN_MAIN_DICT = "${dict}/jieba.dict.utf8";
    NU_HAN_USER_DICT = "${dict}/user.dict.utf8";
    NU_HAN_FIXTURE = ../tests/scrollback/word-segmentation.json;
    patches =
      (old.patches or [])
      ++ [
        ./nushell/nushell-keep-selection.patch
        ./nushell/nushell-han-word.patch
        ./nushell/nushell-han-lock.patch
      ];
  })
