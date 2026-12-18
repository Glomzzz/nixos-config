# Flake checks: the tests under tests/<area>/ that run on their own, with no built artifact and no live session.
# Each check runs the area's own entry point in the Nix sandbox, against a copy of only the files that area reads.
#
# Left out on purpose, run by hand as their headers say:
# - nushell-completions needs the generated completion files of a Home Manager build, plus carapace and fish.
# - yubikey-pin needs the built yubikey-pin-relay.
#
# Linux only: motion-focus and region-click exercise the keyd and niri side of the motion layer, which has no
# counterpart on the Mac.
{pkgs}: let
  inherit (pkgs) lib;
  src = lib.fileset.toSource {
    root = ../.;
    fileset = lib.fileset.unions [
      ./motion-focus
      ./region-click
      ./scrollback
      ./firefox-motion-keys
      ../dotfiles/motion
      ../dotfiles/nushell
      ../dotfiles/niri
      ../dotfiles/firefox/motion-keys
    ];
  };
  # Runs COMMAND from the root of a writable copy of the sources. The copy gets its shebangs patched because the sandbox
  # has no /usr/bin/env, and some tests start scripts (the fake keyd and niri) directly. The tests make their own
  # temporary directories.
  check = name: tools: command:
    pkgs.runCommand "test-${name}" {nativeBuildInputs = tools;} ''
      export HOME=$TMPDIR
      cp -r ${src} source
      chmod -R u+w source
      patchShebangs source
      cd source
      ${command}
      touch $out
    '';
  nuTest = area:
    check area [pkgs.nushell pkgs.procps pkgs.coreutils] "nu --no-config-file tests/${area}/run.nu";
in
  lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
    motion-focus = nuTest "motion-focus";
    region-click = nuTest "region-click";
    scrollback = nuTest "scrollback";
    firefox-motion-keys =
      check "firefox-motion-keys" [pkgs.nodejs]
      "node tests/firefox-motion-keys/paragraphs.test.mjs";
  }
