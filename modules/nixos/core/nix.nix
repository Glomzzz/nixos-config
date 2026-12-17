_: {
  # Experimental features, the trusted-user set and the age-based GC (automatic, 30 days) are shared
  # with the Mac mini: modules/shared/nix-base.nix. Only the schedule is set here.
  imports = [../../shared/nix-base.nix];

  nix.gc = {
    dates = "weekly";
    randomizedDelaySec = "45min";
    persistent = true;
  };

  nix.settings = {
    # The root filesystem is Btrfs; avoid Nix hard-link deduplication, which
    # defeats copy-on-write sharing and adds needless store maintenance cost.
    auto-optimise-store = false;
    download-buffer-size = 524288000;
    min-free = 1 * 1024 * 1024 * 1024;
    max-free = 5 * 1024 * 1024 * 1024;
  };
}
