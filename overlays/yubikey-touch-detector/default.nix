# Names the program that asked for a YubiKey touch in the notification and journals every prompt, so a touch request
# can be traced to its requester. Applied to pkgs.yubikey-touch-detector on the machines that run it
# (modules/home/desktop/niri/yubikey-touch.nix). Remove it if upstream attributes the requester itself.
_: prev: {
  yubikey-touch-detector = prev.yubikey-touch-detector.overrideAttrs (old: {
    patches = (old.patches or []) ++ [./requester.patch];
    postPatch =
      (old.postPatch or "")
      + ''
              cp ${./requester_linux.go} notifier/requester_linux.go
              # Journal every touch prompt (requester names only) for later review.
              substituteInPlace notifier/libnotify.go \
                --replace-fail 'if err := showNotification(conn, &reference, &notification); err != nil {' \
                'log.Infof("YubiKey touch requested: %s", notification.Summary)
        		if err := showNotification(conn, &reference, &notification); err != nil {'
      '';
    doCheck = false;
  });
}
