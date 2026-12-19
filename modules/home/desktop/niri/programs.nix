{
  config,
  lib,
  pkgs,
  ...
}:
let
  screenshotAnnotate = pkgs.writeNuApplication {
    name = "screenshot-annotate";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.grim
      pkgs.slurp
      pkgs.satty
      pkgs.wl-clipboard
    ];
    file = ./scripts/screenshot-annotate.nu;
  };
  # Focus an existing window by app-id/title instead of launching a duplicate.
  runOrRaise = pkgs.writeNuApplication {
    name = "niri-run-or-raise";
    runtimeInputs = [ pkgs.niri ];
    file = ./scripts/run-or-raise.nu;
  };
  androidMountPoint = "${config.home.homeDirectory}/mnt/android";
  androidPhone = pkgs.writeNuApplication {
    name = "android-phone";
    runtimeInputs = with pkgs; [
      android-file-transfer
      coreutils
      findutils
      libnotify
      util-linux
    ];
    text =
      builtins.replaceStrings
        [ "@mountPoint@" "@fusermount3@" ]
        [ androidMountPoint "/run/wrappers/bin/fusermount3" ]
        (builtins.readFile ./scripts/android-phone.nu);
  };
in
{
  # Viewers and daemons that KDE used to supply. Each entry here replaces a
  # Plasma component rather than adding something new.
  home.packages = with pkgs; [
    # FUSE-backed MTP mount used by the Dirvish Android commands.
    androidPhone

    # Focus or launch a window, using niri's window list over IPC.
    runOrRaise

    # Region select -> annotate -> save/clipboard. niri's own `screenshot`
    # action saves straight to disk with no editing step, so satty needs its
    # own path in. Bound to Mod+Shift+S in dotfiles/niri/config.kdl.
    # niri spawns commands with a minimal environment, so coreutils is
    # referenced by store path rather than assumed to be on PATH.
    screenshotAnnotate
    satty
    grim
    slurp

    # Screen recording.
    wl-screenrec
    # wl-copy / wl-paste. cliphist depends on this.
    wl-clipboard

    # Image viewer, replacing loupe.
    oculante

    # Archive manager, replacing Ark and preventing PrismLauncher from becoming
    # the incidental default for ZIP files.
    file-roller

    # Fallback drag source for marked Dirvish files.  PGTK can initiate native
    # drags too; ripdrag remains useful for less cooperative XWayland targets.
    ripdrag

    # Native PipeWire GUI replacing the terminal mixer.
    pwvucontrol
    # gnome-keyring front end (replaces kwalletmanager). Needed to change the
    # login keyring's own password, which is stored inside the keyring file and
    # so cannot be set declaratively. See docs/authentication.md.
    seahorse

    # Hardware keys wired up in dotfiles/niri/config.kdl.
    brightnessctl
    playerctl
  ];
}
