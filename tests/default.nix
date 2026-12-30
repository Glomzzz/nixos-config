# Flake checks: the tests under tests/<area>/ that run on their own, with no built artifact and no live session.
# Each check runs the area's own entry point in the Nix sandbox, against a copy of only the files that area reads.
#
# Left out on purpose, run by hand as its header says:
# - nushell-completions needs the generated completion files of a Home Manager build, plus carapace and fish.
#
# yubikey-pin runs against the relay built from pkgs/by-name/yubikey-pin-relay, in the sandbox: systemd-socket-activate
# stands in for the user socket unit and strace checks which files the client opens. It checks the lock script only
# against fake relay, quickshell, systemctl and loginctl recorders, so a real lock, suspend and unlock stay a manual test.
#
# Linux only: motion-focus and region-click exercise the keyd and niri side of the motion layer, which has no
# counterpart on the Mac.
{ pkgs }:
let
  inherit (pkgs) lib;
  src = lib.fileset.toSource {
    root = ../.;
    fileset = lib.fileset.unions [
      ./motion-focus
      ./shared-models
      ../dotfiles/shared/models.json.tmpl
      ../dotfiles/codex/profile.toml.tmpl
      ../modules/home/dotfiles/codex-migrate.nu
      ../modules/shared/pi-render-secrets.nu
      ./plannotator-inbox
      ./phono
      ../modules/home/desktop/sync-phono-config.nu
      ./dotfiles-sync
      ../modules/home/dotfiles/sync.nu
      ../modules/shared/plannotator-inbox/follow.nu
      ../modules/shared/plannotator-inbox/codex-shim.nu
      ../modules/home/services/plannotator-inbox/follow-package.nu
      ../hosts/darwin/macmini/plannotator-inbox-follow.nu
      ./region-click
      ./scrollback
      ./zellij
      ../dotfiles/zellij/config.kdl
      ./firefox-motion-keys
      ./yubikey-pin
      ../dotfiles/motion
      ../dotfiles/nushell
      ../dotfiles/niri
      ../dotfiles/quickshell
      ../dotfiles/firefox/motion-keys
      ../modules/home/desktop/niri/lock-screen.nu
      ../modules/home/desktop/niri/lock.nix
    ];
  };
  # Runs COMMAND from the root of a writable copy of the sources. The copy gets its shebangs patched because the sandbox
  # has no /usr/bin/env, and some tests start scripts (the fake keyd and niri) directly. The tests make their own
  # temporary directories.
  check =
    name: tools: command:
    pkgs.runCommand "test-${name}" { nativeBuildInputs = tools; } ''
      export HOME=$TMPDIR
      cp -r ${src} source
      chmod -R u+w source
      patchShebangs source
      cd source
      ${command}
      touch $out
    '';
  yubikeyPinRelay = pkgs.callPackage ../pkgs/by-name/yubikey-pin-relay/package.nix { };
  nuTest =
    area:
    check area [ pkgs.nushell pkgs.procps pkgs.coreutils ] "nu --no-config-file tests/${area}/run.nu";
in
lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
  shared-models = check "shared-models" [
    pkgs.nushell
    pkgs.coreutils
    (pkgs.callPackage ../pkgs/by-name/codex/package.nix { })
  ] "nu --no-config-file tests/shared-models/run.nu";
  motion-focus = nuTest "motion-focus";
  phono = nuTest "phono";
  plannotator-inbox = nuTest "plannotator-inbox";
  dotfiles-sync = nuTest "dotfiles-sync";
  region-click = nuTest "region-click";
  scrollback = nuTest "scrollback";
  zellij = nuTest "zellij";
  firefox-motion-keys = check "firefox-motion-keys" [
    pkgs.nodejs
  ] "node tests/firefox-motion-keys/paragraphs.test.mjs";
  yubikey-pin =
    check "yubikey-pin"
      [
        pkgs.nushell
        pkgs.procps
        pkgs.coreutils
        pkgs.findutils
        pkgs.strace
        pkgs.systemd
      ]
      ''
        nu --no-config-file tests/yubikey-pin/spec.nu --bin ${yubikeyPinRelay}/bin/yubikey-pin-relay
        nu --no-config-file tests/yubikey-pin/run.nu --impl rust --bin ${yubikeyPinRelay}/bin/yubikey-pin-relay
      '';
}
