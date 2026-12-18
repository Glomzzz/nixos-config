# Substituter selection shared by NixOS and nix-darwin. Each platform imports the
# selector4nix module for its service manager (systemd or launchd) next to this file.
_: {
  services.selector4nix = {
    enable = true;
    # The local listener is prepended, so cache.nixos.org stays as a fallback
    # whenever selector4nix is not running.
    configureSubstituter = "prepend";
    enablePersistentCaching = true;
    # Two upstream streams per host. Measured: four concurrent NAR downloads failed on
    # every route, while two succeeded on direct and both proxies.
    settings.network.max_concurrent_requests = 2;
    # The default 30 s is shorter than a 16 MB NAR takes through the proxies (28-62 s).
    settings.network.nar_timeout_secs = 300;
    settings.substituters = [
      # Lower priority value wins. USTC is preferred when it answers as fast.
      {
        url = "https://mirrors.ustc.edu.cn/nix-channels/store/";
        priority = 30;
      }
      { url = "https://cache.nixos.org/"; }
    ];
  };

  # Upstream's own cache, from its README. It avoids compiling the Rust package
  # during deploy. Drop these two lines to build from source instead.
  nix.settings = {
    substituters = [ "https://selector4nix.cachix.org/" ];
    trusted-public-keys = [
      "selector4nix.cachix.org-1:wovVlT07In5JCVz2tFgxPQTLpnN8hZT6P/RwfFcz3KE="
      # selector4nix.cachix.org re-serves nix-community's cache entries without
      # re-signing them (its README: it depends on nix-community.cachix.org to
      # avoid duplicating store paths), so those narinfos need nix-community's
      # key trusted here as well.
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
    ];
  };
}
