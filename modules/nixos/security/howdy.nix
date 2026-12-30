_: {
  # Enroll/test the IR camera before enabling the new generation:
  #   sudo linux-enable-ir-emitter configure
  #   sudo howdy add
  #   sudo howdy test
  # quickshell-lock prompts for the password first; an empty or wrong password starts
  # Howdy, then falls back to YubiKey touch if recognition fails or the camera is
  # absent. Sudo tries Howdy first, then the password, then touch. Ordering is in
  # yubikey.nix.
  # Initial password login is unaffected. See docs/authentication.md.
  services.howdy = {
    enable = true;
    control = "required";
    settings.video.device_path = "/dev/video2";
  };

  # Howdy normally applies to every PAM service. Opt in only for sudo and
  # quickshell-lock; SSH, login, su and polkit remain password/key based.
  security.pam = {
    howdy.enable = false;
    services = {
      sudo.howdy = {
        enable = true;
        control = "sufficient";
      };
      quickshell-lock.howdy = {
        enable = true;
        # yubikey.nix orders Howdy after pam_unix for quickshell-lock: the password
        # prompt comes first, and a failed face match does not veto a password.
        control = "sufficient";
      };
    };
  };
}
