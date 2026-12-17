# Mac mini (Apple M4, aarch64-darwin): nix-darwin host for the existing macOS account glom.
# nix-darwin does not create or take over that account: it is not in users.knownUsers, so
# users.users.glom only tells Home Manager where the home directory is. The nushell login
# shell is set by hand with chsh once nushell is listed in /etc/shells.
{
  config,
  inputs,
  lib,
  pkgs,
  username,
  hostname,
  ...
}: {
  imports = [
    # Overlays (local pkgs, the patched nushell, rust-overlay) and allowUnfree, shared with NixOS.
    ../../../modules/shared/overlays.nix
    ../../../modules/shared/home-manager
    # Substituters: selector4nix picks between USTC and cache.nixos.org, as on NixOS. It uses no
    # proxy until mihomo runs on the Mac, then goes through it as on NixOS. Plus the Cachix caches.
    inputs.selector4nix.darwinModules.selector4nix
    ../../../modules/shared/selector4nix.nix
    ../../../cachix.nix
    ../../../modules/shared/cachix-client.nix
    ../../../modules/shared/tailnet-serve/options.nix
    ../../../modules/shared/tailscale.nix
    ../../../modules/shared/plannotator-inbox.nix
    ../../../modules/shared/nix-base.nix
    ../../../modules/shared/login-shell.nix
    # Every sops secret on this Mac (cloudflared, concord, mihomo, frpc, pi) decrypts with its own SSH host key.
    inputs.sops-nix.darwinModules.sops
    ../../../modules/shared/sops-host-key.nix
    ./tailnet-serve.nix
    ./docker.nix
    ./cloudflared.nix
    ./mihomo.nix
    ./concord.nix
    ./graalvm.nix
    ./frpc.nix
    ./plannotator-inbox.nix
    # The model API keys and the GitHub read token, shared with the laptop, and the render that
    # turns them into pi's auth.json and models.json at login.
    ../../../modules/shared/sops-pi.nix
    ./pi-render-secrets.nix
  ];

  nixpkgs.hostPlatform = "aarch64-darwin";

  networking.hostName = hostname;
  networking.computerName = hostname;

  # Serve the loopback proxy locally on Concord; see docs/macmini.md for the cutover and for going back to
  # mihomo (services.macmini-mihomo.enable = true, this one off: they share 127.0.0.1:20172 and the TUN).
  services.macmini-mihomo.enable = false;
  services.macmini-concord.enable = true;

  # The Cloudflare Tunnel connector that carries mac.route.glomzzz.com. Its token lives in
  # nixos-secrets hosts/macmini.yaml (cloudflare/tunnel/token), decrypted with the Mac's own SSH
  # host key, so the connector runs as the _cloudflared service account instead of Homebrew's root
  # daemon. docs/macmini.md has the switch and the rollback.
  services.macmini-cloudflared.enable = true;

  system.primaryUser = username;
  users.users.${username}.home = "/Users/${username}";

  # Home Manager modules for this host only (the macOS nushell config directory).
  home-manager.users.${username}.imports = [./home.nix];

  # Download macOS updates but never install them by themselves. FileVault is on, so an
  # unattended update restart leaves the Mac at the login screen with cloudflared, sshd and
  # Tailscale down until someone logs in at the machine. Security responses still install.
  system.defaults.SoftwareUpdate.AutomaticallyInstallMacOSUpdates = false;

  # nushell is listed in /etc/shells by modules/shared/login-shell.nix so chsh accepts it. Installing it in the
  # system profile makes that listed path exist: sshd refuses every login ("shell ... does not exist") when the
  # login shell is missing. Same package as Home Manager's nushell.
  environment.systemPackages = [pkgs.nushell];

  # The RSA host key is not a recipient of any secrets file, so GnuPG is not used for decryption here.
  sops.gnupg.sshKeyPaths = [];

  # A one-shot `ssh mac-mini CMD` runs `nu -c CMD`, which skips env.nu, so without this the command
  # sees only sshd's /usr/bin:/bin:/usr/sbin:/sbin (no git-receive-pack, nix-store or brew). sshd
  # applies SetEnv after its default PATH; checked with a temporary sshd on the Mac. The value is
  # the login PATH: Home Manager's session dirs, then nix-darwin's systemPath for this user.
  # StreamLocalBindUnlink lets the laptop's RemoteForward replace the local ~/.gnupg/S.gpg-agent
  # socket when sshd binds the YubiKey forwarding path.
  services.openssh.extraConfig = let
    home = config.users.users.${username}.home;
    systemPath = lib.replaceStrings ["$HOME" "$USER"] [home username] config.environment.systemPath;
    sessionPath = config.home-manager.users.${username}.home.sessionPath;
  in ''
    SetEnv PATH=${lib.concatStringsSep ":" (sessionPath ++ [systemPath])}
    StreamLocalBindUnlink yes
  '';

  # Homebrew stays for the tools Nix does not install (docs/macmini.md). Its bin dirs sit after the
  # Nix profiles (order 1000) and before /usr/local/bin and the system dirs (order 1200): a tool
  # that Nix also installs resolves to the Nix copy, and Homebrew's still precede the /usr/bin
  # stubs that only open the Command Line Tools dialog. nushell gets this PATH through Home
  # Manager's session loader, which sources nix-darwin's set-environment.
  environment.systemPath = lib.mkOrder 1100 ["/opt/homebrew/bin:/opt/homebrew/sbin"];

  # brew uses the TUNA mirror, because the Mac cannot reach GitHub directly.
  environment.variables = {
    HOMEBREW_BREW_GIT_REMOTE = "https://mirrors.tuna.tsinghua.edu.cn/git/homebrew/brew.git";
    HOMEBREW_CORE_GIT_REMOTE = "https://mirrors.tuna.tsinghua.edu.cn/git/homebrew/homebrew-core.git";
    HOMEBREW_API_DOMAIN = "https://mirrors.tuna.tsinghua.edu.cn/homebrew-bottles/api";
    HOMEBREW_BOTTLE_DOMAIN = "https://mirrors.tuna.tsinghua.edu.cn/homebrew-bottles";
  };

  # nix.package stays nix-darwin's default, pkgs.nix, the same Nix as NixOS. The first switch
  # replaces the Lix that the installer put on the Mac.

  # Fixed-output downloads (GitHub sources) run in the nix-daemon, which reads only its launchd
  # environment. mihomo runs on the Mac and listens on 127.0.0.1:20172, so these settings reach it
  # there; selector4nix itself stays direct (modules/shared/selector4nix.nix).
  launchd.daemons.nix-daemon.serviceConfig.EnvironmentVariables =
    import ../../../modules/shared/nix-proxy-env.nix {inherit lib;};

  # Rollback generations: weekly, as on NixOS (modules/nixos/core/nix.nix). Keeping 30 days comes from
  # modules/shared/nix-base.nix.
  nix.gc = {
    interval = {
      Weekday = 0;
      Hour = 3;
      Minute = 0;
    };
  };

  # nix-darwin compatibility baseline, not a release number; see docs/state-version.md.
  system.stateVersion = 6;
}
