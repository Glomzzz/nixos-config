# Mac mini (nix-darwin)

`darwinConfigurations.macmini` is the Mac mini: Apple M4 (`aarch64-darwin`), macOS
account `glom`, home directory `/Users/glom`. The host is `hosts/darwin/macmini/`.

This laptop can only evaluate it. Building and activating run on the Mac
(`sudo darwin-rebuild switch`); the first-deployment procedure is not written yet.

## The account

nix-darwin does not create or take over `glom`: the account is not in
`users.knownUsers`, so `users.users.glom` only tells Home Manager where the home
directory is. nushell is listed in `/etc/shells`; the login shell is changed by hand
with `chsh`, using the path listed there.

## Shared with the Linux hosts

- Inputs: the same `flake.lock`, so `just update` moves both platforms together.
- Overlays: `hosts/nixos/overlays.nix` (local packages, the patched nushell,
  rust-overlay, allowUnfree).
- Home Manager: `modules/shared/home-manager` and the cross-platform
  `modules/home`, but not `modules/home/linux.nix`. Dotfiles are linked from
  `~/nixos-config/dotfiles`, so the Mac needs a checkout at `~/nixos-config`.
- `modules/shared/`: selector4nix (USTC first, `cache.nixos.org` as fallback), the
  Cachix caches, Tailscale, and the Docker CLI with its nushell completions.
- OpenPGP card: gpg with the public certificate, scdaemon over PC/SC, and gpg-agent
  with SSH support (`modules/home/programs/dev/openpgp.nix`).

## Different on the Mac

- **Substituters**: selector4nix runs as a launchd daemon. For now it uses no proxy,
  because mihomo does not run on the Mac yet; once mihomo is set up there, it goes
  through the proxy as on Linux. It chooses between the mirrors by itself.
- **Docker**: colima runs a Linux VM, started as a launchd agent at login, with
  colima's defaults (2 CPUs, 2 GiB memory); `docker-client` provides `docker`
  (`hosts/darwin/macmini/docker.nix`). Linux keeps rootless Docker.
- **Tailscale**: the open-source `tailscaled` as a launchd daemon, managed with the
  `tailscale` CLI, with no menu-bar app. It conflicts with the Tailscale app, so
  before activation uninstall the app and its network extension and delete the old
  `mac-mini` node in the Tailscale admin page. Then log in with
  `sudo tailscale up --hostname=mac-mini`. Other hosts find the Mac by that name
  (the SSH proxy, the SMB mount, the restic backup); a leftover node would make the
  new one `mac-mini-1`.
- **PIN entry**: gpg-agent asks with `pinentry_mac`. The saved-PIN relay is
  Linux-only.
- **Commit signing**: not configured. Commits made on the Mac are signed with a key
  on another Mac mini, not with the YubiKey.
- **Emacs**: the Cocoa build of the same release instead of pgtk.
- **Nix**: flakes enabled, `trusted-users` is `root` only, and garbage collection
  runs weekly and deletes generations older than 30 days.
- **GNU tools**: GNU sed, grep and tar are not installed system-wide, because they
  would shadow macOS's own; a script that needs them brings its own copy.

### Not on the Mac

`modules/home/linux.nix` holds what only works on Linux: the niri desktop and its
tools, foot, fuzzel, the Wayland dotfiles, mail, the systemd user services
(`pi-render-secrets`, the Emacs daemon, the PIN relay), YubiKey commit signing,
the Linux GUI apps (`communication.nix`, `multimedia.nix`), Android tools,
plannotator (its package fetches Linux binaries only), ix, cockpit-tools,
logisim-evolution, nix-alien and sysstat. Elsewhere the Mac skips packages without a
macOS build: `scrollback-word-broker` (it calls `prctl`, so the kitty scrollback
viewer has no Chinese word motion), valgrind, the WebKitGTK libraries for Rust, and
the SSH entry for the Mac mini itself.

## Checks from Linux

- `just check-mac` evaluates the Mac system. `just update` and `just upgrade NAME` run
  it when they finish. It catches evaluation errors only: whether a package
  compiles on macOS shows on the Mac.
- `just update-pkgs update PKG`: after the package builds on Linux and passes its
  gate, update-pkgs evaluates it for `aarch64-darwin` (packages without macOS
  support are skipped) and reverts the update if that fails. For packages that pin a
  download per platform (`pkgs/bun.nix`), it first downloads the other platforms'
  files at the new version and replaces their hashes.
