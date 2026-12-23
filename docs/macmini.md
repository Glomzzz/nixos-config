# Mac mini (nix-darwin)

`darwinConfigurations.macmini` is the Mac mini: Apple M4 (`aarch64-darwin`), macOS
account `glom`, home directory `/Users/glom`. The host is `hosts/darwin/macmini/`.

This laptop can only evaluate it. Building and activating run on the Mac; see
[Commands on the Mac](#commands-on-the-mac) and [First deployment](#first-deployment).

## The account

nix-darwin does not create or take over `glom`: the account is not in
`users.knownUsers`, so `users.users.glom` only tells Home Manager where the home
directory is. nushell is listed in `/etc/shells`; the login shell is changed by hand
with `chsh`, using the path listed there.

## Shared with the Linux hosts

- Inputs: the same `flake.lock`, so `just update` moves both platforms together.
- Overlays: `modules/shared/overlays.nix` applies `overlays/default.nix` (local packages, the patched nushell,
  rust-overlay, the anydesk and howdy overrides) and allowUnfree.
- Home Manager: `modules/shared/home-manager` and the cross-platform
  `modules/home`, but not `modules/home/linux.nix`. Dotfiles are linked from
  `~/nixos-config/dotfiles`, so the Mac needs a checkout at `~/nixos-config`.
- `modules/shared/`: selector4nix (USTC first, `cache.nixos.org` as fallback), the
  Cachix caches, Tailscale, and the Docker CLI with its nushell completions.
- OpenPGP card: gpg with the public certificate, scdaemon over PC/SC, and gpg-agent
  with SSH support (`modules/home/programs/dev/openpgp.nix`).

## Different on the Mac

- **Substituters**: selector4nix runs as a launchd daemon and chooses between
  the mirrors. Nix source downloads use the loopback proxy described below.
- **Docker**: colima runs a Linux VM, started as a launchd agent at login, with
  colima's defaults (2 CPUs, 2 GiB memory); `docker-client` provides `docker`
  (`modules/darwin/docker.nix`). Linux keeps rootless Docker.
- **Tailscale**: the open-source `tailscaled` as a launchd daemon, managed with the
  `tailscale` CLI, with no menu-bar app. It conflicts with the Tailscale app, so
  before activation uninstall the app and its network extension and delete the old
  `mac-mini` node in the Tailscale admin page. Then log in with
  `sudo tailscale up --hostname=mac-mini`. Other hosts find the Mac by that name
  (the SSH proxy, the SMB mount, the restic backup); a leftover node would make the
  new one `mac-mini-1`.
- **PIN entry**: gpg-agent asks with `pinentry_mac`. The saved-PIN relay is
  Linux-only.
- **gpg-agent start**: a launchd agent runs `gpgconf --launch gpg-agent` once at
  login, so the agent uses the standard `~/.gnupg` sockets that `SSH_AUTH_SOCK`
  names. Home Manager's socket-activated job does not work on macOS
  (`--supervised` needs systemd's sockets), so `openpgp.nix` overrides it.
- **SSH from the laptop**: `~/.ssh/id_ed25519_macmini` (no passphrase) authenticates the
  `macmini mac-mini` entry, and that entry sets `IdentityAgent none` so the YubiKey is
  never offered first: ssh tries agent keys before file keys, and with the agent on every
  connection waited for a touch. The Mac authorizes the key with
  `from="192.168.1.0/24,100.64.0.0/10,127.0.0.1"` in `~/.ssh/authorized_keys`; the YubiKey
  entry next to it remains for other machines, and reaching the Mac with the card means
  `ssh -S none -o ClearAllForwardings=yes -o IdentityAgent=$SSH_AUTH_SOCK -i ~/.ssh/yubikey-openpgp.pub mac-mini`.
  This bypasses connection sharing without replacing an existing signing forward.
- **Commit signing**: configured in the shared `openpgp.nix` (Git
  `user.signingkey`/`gpg.format`, `commit.gpgsign = false`, and Jujutsu's
  signing-on-push settings). Commits are signed only with the YubiKey; on the Mac
  the signature requests travel through the laptop's SSH `RemoteForward` to its
  restricted extra socket (`docs/yubikey.md`). The forward replaces
  `~/.gnupg/S.gpg-agent` while the SSH connection is open.
- **Cloudflare tunnel**: `hosts/darwin/macmini/cloudflared.nix` runs the tunnel
  connector with the Nix cloudflared, as the `_cloudflared` service account rather
  than root, with `--token-file` so the token stays out of the process list. The
  token comes from `secrets/hosts/macmini.yaml` (`cloudflare/tunnel/token`) and is
  decrypted with the Mac's own SSH host key.
  `services.macmini-cloudflared.enable` switches it on. The Homebrew daemon is
  removed after the first deploy that runs the Nix one (see the Homebrew step).
- **Emacs**: the Cocoa build of the same release instead of pgtk.
- **GraalVM**: Oracle GraalVM 21 and 25 from `pkgs/by-name/graalvm-oracle/package.nix`, wired up in
  `modules/darwin/graalvm.nix`. They stay off PATH: GraalVM and the JDK that
  jdt-language-server runs on all ship `bin/java`, and macOS refuses to build one
  profile with two equal-priority packages that ship the same file. Use
  `$GRAALVM_21_HOME/bin/java` or `$GRAALVM_25_HOME/bin/native-image`; the same JDKs
  are linked as `~/.local/share/graalvm/21` and `~/.local/share/graalvm/25`.
  `native-image` needs Apple's Command Line Tools, which this Mac does not have.
- **frp**: `hosts/darwin/macmini/frpc.nix` runs `frpc` from nixpkgs' `frp`
  (0.72.1, from the binary cache) as a launchd daemon (`org.nixos.frpc`, user `glom`,
  KeepAlive, RunAtLoad). The configuration is `frpc-config.nix` rendered to
  `frpc.json`; the auth token comes from nixos-secrets
  `secrets/hosts/macmini.yaml` (`frp/token`) and reaches frpc through the
  `FRP_TOKEN` environment variable, because frp renders its config file as a Go
  template before parsing it, so the token is never in the Nix store. Like
  cloudflared, the module declares nothing until that secrets file exists. It
  replaces the hand-installed `/Users/glom/frp/frpc` (0.72.0) and
  `/Library/LaunchDaemons/com.frp.frpc.plist`; frpc logs to
  `~/Library/Logs/frpc.log` and rotates there.
- **Plannotator**: the same `plannotator` CLI, from the aarch64-darwin release asset
  in `pkgs/by-name/plannotator/package.nix`, with the same session variables as the laptop, so the
  review servers (plan review, code review, annotate) listen on
  `0.0.0.0:19432-19439` and the Inbox runs here too
  (`hosts/darwin/macmini/plannotator-inbox.nix`).

  The Inbox always binds loopback and picks a new port at every start, so
  `plannotator-inbox-lan` (`socat`, launchd agent) forwards port 34802 to it and
  `plannotator-inbox-connect` reads the current port per connection. Reaching either
  from another machine:

  | What | Address |
  | --- | --- |
  | Inbox, home LAN or tailnet | `http://192.168.1.4:34802/` or `http://mac-mini:34802/` |
  | Inbox, through WARP | `http://mac.route.glomzzz.com:34802/` |
  | review servers, through WARP | `http://mac.route.glomzzz.com:<port>` (the port the CLI prints) |

  The Zero Trust route `mac.route.glomzzz.com` dials the Mac's LAN address and keeps
  the requested port, so a review server on 19432 arrives on 19432. A review server
  refuses a Host it was not told about (`403 host_not_allowed`), and the address the
  CLI prints is loopback, so `PLANNOTATOR_ALLOWED_HOSTS` in
  `modules/home/programs/dev/plannotator.nix` admits the names a device uses:
  hostname, `<hostname>.local`, `.ts.net` and `.glomzzz.com`. Private addresses
  need no entry. Measured: 19432 over the route answered 403 before that entry and
  200 after it. Its DNS answer
  comes from Gateway, so the laptop needs its proxy to send that name and
  `172.64.128.0/20` to `warp` (`modules/shared/mihomo/base.nix`), which it already
  does.

  macOS has no per-port firewall: the application firewall in
  `/usr/libexec/ApplicationFirewall/socketfilterfw` decides per binary and silently
  drops connections to a Nix store binary nobody allowed (checked: the same
  listener reachable from the Mac itself refused every connection from the laptop).
  Activation therefore runs `--add` and `--unblockapp` for `socat` and for
  `plannotator`'s own Bun binary; a new version of either brings a new store path, so
  the list keeps the old entries, which name paths nothing runs any more.

  The Inbox starts at login. During the session, launchd restarts it after a crash
  but respects a clean `plannotator inbox stop`. A detached Inbox can survive a
  deploy and cause the new LaunchAgent to exit successfully. After reloading the
  agents, activation compares `plannotator inbox status --json` with the PID in
  `launchctl list` and the installed CLI version. On a mismatch it stops the
  serving Inbox, starts `org.nixos.plannotator-inbox` through launchd and checks
  both again. A stopped or already managed, up-to-date Inbox is left alone.
  Logs: `~/Library/Logs/plannotator-inbox{,.err}.log`. `plannotator-paste` is Linux-only.
- **ffmpeg**: 9.1 on both hosts, by two routes, without touching `pkgs.ffmpeg`.
  Linux builds it from source (`pkgs/by-name/ffmpeg91/package.nix` overrides nixpkgs' 9.0.2 recipe
  with the 9.1 tarball and drops the patches and configure flags that 9.1 no longer
  takes). The Mac cannot compile it (no Command Line Tools, and nixpkgs' toolchain
  does not run there), so the command-line `ffmpeg` and `ffprobe` come from
  `pkgs/by-name/ffmpeg-prebuilt/package.nix`, the static arm64 release build.
  The package is exposed as `ffmpeg91`, not as `ffmpeg`: the package lists a person
  runs (`modules/home/programs/cli/packages.nix` and `multimedia.nix`) take 9.1,
  while `pkgs.ffmpeg` stays nixpkgs' 9.0.2 everywhere, because `ffmpegthumbnailer`
  (in the shared Emacs packages) and the Qt/mpv stack link against its libraries.
  Replacing it in the overlay instead pulls the new ABI through QtWebEngine, qt3d and
  qtmultimedia, which is a multi-hour rebuild.
- **Nix**: nix-darwin's default package, the same Nix as NixOS (the first switch
  replaces the Lix that the Lix installer put there). Flakes enabled, `trusted-users`
  is `root` only, and garbage collection runs weekly and deletes generations older
  than 30 days.
- **Homebrew**: kept only for what Nix does not replace; the Homebrew step below
  removes the rest. `/opt/homebrew/bin`
  and `/opt/homebrew/sbin` come after the Nix profiles in PATH and before the system
  directories, so a tool both install resolves to the Nix copy. nushell gets this PATH
  through Home Manager's session loader, which sources nix-darwin's
  `set-environment`. `brew` uses the TUNA mirror (`HOMEBREW_*` in
  `environment.variables`).
- **GNU tools**: GNU sed, grep and tar are not installed system-wide, because they
  would shadow macOS's own; a script that needs them brings its own copy.
- **XDG variables**: `xdg.enable` in `modules/home/default.nix` sets
  `XDG_{BIN,CACHE,CONFIG,DATA,STATE}_HOME` in the session environment on both hosts.
  Linux used to get them only from `modules/home/desktop/xdg.nix`, which the Mac does
  not import, and without `XDG_CACHE_HOME` bun installs its globals in `~/.bun/bin`
  instead of the `~/.cache/.bun/bin` that `home.sessionPath` puts on PATH.
- **nushell config directory**: nushell uses `$XDG_CONFIG_HOME/nushell` when the
  variable is set and otherwise the platform directory,
  `~/Library/Application Support/nushell`, which is what a launchd login session gets
  (no `XDG_CONFIG_HOME`). Home Manager writes the config to `~/.config/nushell` on
  both hosts, so `hosts/darwin/macmini/home.nix` links the `config.nu` and `env.nu` in the
  platform directory to those two files at activation. Without the links the login shell
  and every subshell read different files. Only the two files are linked: the platform
  directory also holds nushell's own history and vendor autoloads.
- **pi**: installed per host with `bun install -g @earendil-works/pi-coding-agent`, so
  the binary is `~/.cache/.bun/bin/pi`. The configuration in `~/.pi/agent` is the
  repo's `dotfiles/pi` checkout. Credentials are not host-local: sops-nix decrypts
  `shared/apikey.yaml` with the Mac's own SSH host key and installs
  `/run/secrets/pi/apikey.json`, and a launchd user agent
  (`modules/darwin/pi-render-secrets.nix`) renders `auth.json` and `models.json`
  and Codex's S2A profiles from the shared templates at login, on template
  changes and every 300 s. No `pi login` is needed. Home Manager cannot
  declare that agent: on this host it builds its own nixpkgs, and naming any Home
  Manager launchd agent recurses, so the agent is a nix-darwin one.

### Not on the Mac

`modules/home/linux.nix` holds what only works on Linux: the niri desktop and its
tools, foot, fuzzel, the Wayland dotfiles, mail, the systemd user services
(`pi-render-secrets`, the Emacs daemon, the PIN relay), YubiKey commit signing,
the Linux GUI apps (`communication.nix`, `multimedia.nix`), Android tools,
ix, cockpit-tools,
plannotator-paste,
logisim-evolution, nix-alien and sysstat. Elsewhere the Mac skips packages without a
macOS build: `scrollback-word-broker` (it calls `prctl`, so the kitty scrollback
viewer has no Chinese word motion), valgrind, the WebKitGTK libraries for Rust, and
the SSH entry for the Mac mini itself.

## Commands on the Mac

The Mac cannot reach GitHub directly (github.com times out; the USTC mirror and
cache.nixos.org answer). The Mac host config runs Concord on `127.0.0.1:20172`, so
the recipes that run there have their proxy without help from the laptop.

Only a first activation or a rollback, when the Mac has no working local proxy, needs the
laptop's proxy. On the laptop, before such a run:

```bash
just mac-tunnel        # background ssh -R 20172:127.0.0.1:20172 (one key touch)
just mac-tunnel-stop   # close it again afterwards
```

The recipes run in `~/nixos-config` on the Mac and keep the Justfile's proxy
variables (`http://127.0.0.1:20172`, the USTC mirror and private ranges direct).
They use whichever proxy is listening there. Fetching the private `nixos-secrets`
input needs the GitHub
read token in `~/.config/nixos/github-read-token` (an owned regular file, mode
0600), as on Linux; `scripts/with-github-token` adds it to `NIX_CONFIG`.

Without that token file the Mac runs the commands unwrapped: the `nixos-secrets` source
is already in its store, so only a `flake.lock` change to that input needs the token.
`just build` and `just deploy` detect macOS:

```bash
just build      # nix build .#darwinConfigurations.macmini.system, nothing activated
just deploy     # sudo darwin-rebuild switch --flake .#macmini
```

`just mac-bootstrap` is for a first activation only (a fresh install), before
`darwin-rebuild` and `just` are installed. The fish login shell of a fresh Mac has no
`nix` on PATH, so call it by its absolute path:

```bash
/nix/var/nix/profiles/default/bin/nix shell --inputs-from . nixpkgs#just nixpkgs#nushell -c just mac-bootstrap
```

It runs the `darwin-rebuild` of the locked `nix-darwin` input.

## First switch to the local proxy

Do this at the Mac's keyboard, not over SSH. Keep the laptop awake and leave the
existing SSH forward up until the build and checks below are done.

1. With the permanent host config present on the Mac, build and retain its output:

   ```nu
   cd ~/nixos-config
   let next = (nix build --print-out-paths --out-link ./result-concord .#darwinConfigurations.macmini.system | str trim)
   let previous = (/usr/bin/readlink /run/current-system | str trim)
   print {next: $next, previous: $previous}
   nix build --offline --no-link .#darwinConfigurations.macmini.system
   ```

   Keep that terminal open and record both exact `/nix/store` paths. Confirm that
   the candidate differs from the running system, both paths have `activate`, and
   `/nix/var/nix/profiles/system` resolves to `previous`. Before proceeding, check
   `networksetup -getdnsservers Ethernet` and `networksetup -getdnsservers Wi-Fi`,
   and check `-getsearchdomains` for both services as well. This Mac normally has
   no manual DNS or search domains; if that changed, record the manual settings
   instead of assuming that DHCP is the right fallback. Stop here if the offline
   build fails or the profile and running system do not match.
2. On the laptop, close the forward that owns the Mac's port 20172. Use
   `just mac-tunnel-stop` if it was opened with `just mac-tunnel`. For a manually
   opened SSH control master, use `ssh -S SOCKET -O exit glom@192.168.1.4` with
   that master's socket. On the Mac confirm that nothing is listening on the
   port (`/usr/sbin/lsof -nP -iTCP:20172 -sTCP:LISTEN`).
3. At the Mac, switch to the already-built path, without evaluating the flake or
   downloading anything. The first command records a profile generation, just
   like `darwin-rebuild switch`; run the second only if the first succeeds.

   ```nu
   sudo /run/current-system/sw/bin/nix-env -p /nix/var/nix/profiles/system --set $next
   sudo ($next | path join activate)
   ```

4. Check `/run/current-system`, `sudo launchctl print system/org.nixos.concord`,
   the listener on port 20172, and a proxied GitHub request (`curl -fsSI
   --max-time 10 --proxy http://127.0.0.1:20172 https://github.com/`). Then check a **new**
   LAN SSH connection and tailnet SSH/MagicDNS, local DNS and SMB, Cloudflare
   Tunnel, Nix source downloads, and Colima. `/var/lib/mihomo/startup.log` is a
   bounded startup log: `launching-concord` alone does not prove the proxy is up.
   Do not remove the temporary recovery setup until the network checks pass.

### Recover the previous system and laptop proxy

Stay at the Mac's keyboard. Stop the new service with
`sudo launchctl bootout system/org.nixos.concord`. If it never loaded, verify
there is no running job instead. Restore the exact saved profile and activate it
locally, without fetching anything. Run the activation only if the profile
update succeeds. Restore DNS even if activation fails:

```nu
sudo /run/current-system/sw/bin/nix-env -p /nix/var/nix/profiles/system --set $previous
sudo ($previous | path join activate)
sudo /usr/sbin/networksetup -setdnsservers Ethernet Empty
sudo /usr/sbin/networksetup -setdnsservers Wi-Fi Empty
```

The last two commands are for this Mac's normal DHCP baseline, not for a Mac
that had custom DNS. The old nix-darwin config did not manage those network
services, so rolling back the system alone does not undo manually set DNS.
Restore any previously configured search domains too; if there were none,
confirm they are still unset. Confirm `/run/current-system` points to `previous`,
the manual DNS is cleared, and `scutil --dns` shows the expected LAN resolver.
Once port 20172 is free, run `just mac-tunnel` on the laptop and verify a GitHub
request through `http://127.0.0.1:20172` on the Mac. Do not run `just deploy`
from the Concord-enabled checkout again until the failure has been diagnosed.

## The local proxy is Concord

The Mac's local proxy is Concord: `services.concord` (modules/darwin/concord.nix) renders the same profile as the NixOS
hosts and runs it as the launchd daemon `org.nixos.concord`. It owns `127.0.0.1:20172` and the TUN. The state directory
is `/var/lib/mihomo` (the name is historical and shared with NixOS), the startup log is `/var/lib/mihomo/startup.log`
(`launching-concord`), the home directory is `/var/run/concord`, and the dashboard is `http://127.0.0.1:9091` (backend
`127.0.0.1:9090`). To stop it, `sudo launchctl bootout system/org.nixos.concord`; the next `just deploy` starts it again
unless `services.concord.enable` is false. Differences and checks: [docs/concord.md](concord.md).

## First deployment

For a reinstall that still needs the laptop forward, keep
`services.concord.enable = false` in the installation checkout until the
base system is up, then follow the local proxy cutover above. The forward and
Concord cannot listen on port 20172 at the same time.

State before the first activation (checked 2026-12-11): macOS 27.2.1, Nix from the
Lix installer (Lix 2.95.1), `_nixbld1-32` with UIDs 351-382 and group 350 (the
nix-darwin defaults), no `/run`, FileVault on, about 32 GiB free, Homebrew in
`/opt/homebrew`, no Command Line Tools. The Mac has no Command Line Tools, so
`/usr/bin/git` and `/usr/bin/python3` only open an install dialog; use Homebrew's
or Nix's copies.

FileVault stops a rebooted Mac at the login screen, with no SSH, Tailscale or tunnel
until someone logs in. Nothing below needs a reboot.

1. **Disk**: check `df -h /`. A dry run on 2026-12-11 showed 2461 paths to fetch
   (5.5 GiB download, 28.7 GiB unpacked) and 923 derivations to build, about ten of
   them real compiles that no cache has (the patched nushell, jj-bond,
   mandible, fff-emacs-helper, selector4nix, pi-lsp,
   chinese-word-segmentation; jujutsu was on this list until it moved to nixpkgs' cached build). Keep 40 GiB or more free.
2. **Tailscale**: from the Mac's keyboard or over the home network
   (`192.168.1.4`), not over Tailscale: quit and delete `Tailscale.app` and remove
   its network extension, `brew uninstall tailscale`, and delete the old `mac-mini`
   node in the Tailscale admin page.
3. **Checkout and proxy**: `~/nixos-config` and `~/nixos-secrets` were copied from
   the laptop (tar over ssh), and the flake inputs were added to the Mac's store from
   the laptop's, because the Mac cannot fetch them from GitHub. Put the GitHub read
   token in `~/.config/nixos/github-read-token` with mode 0600. Start `just
   mac-tunnel` on the laptop. Fixed-output downloads run in the Lix nix-daemon, which
   reads only its own environment, so until nix-darwin manages it, add the proxy to
   its plist (back it up first):

   ```bash
   cp /Library/LaunchDaemons/org.nixos.nix-daemon.plist ~/org.nixos.nix-daemon.plist.orig
   sudo /usr/libexec/PlistBuddy -c 'Add :EnvironmentVariables dict' -c 'Add :EnvironmentVariables:http_proxy string http://127.0.0.1:20172' -c 'Add :EnvironmentVariables:https_proxy string http://127.0.0.1:20172' -c 'Add :EnvironmentVariables:no_proxy string localhost,127.0.0.1,::1,10.0.0.0/8,172.16.0.0/12,192.168.0.0/16,100.64.0.0/10,mirrors.ustc.edu.cn' /Library/LaunchDaemons/org.nixos.nix-daemon.plist
   sudo launchctl bootout system/org.nixos.nix-daemon
   sudo launchctl bootstrap system /Library/LaunchDaemons/org.nixos.nix-daemon.plist
   ```

   The first activation replaces this plist with nix-darwin's, which sets the same
   variables from `modules/shared/nix-proxy-env.nix`.
4. **Activate**: the `just mac-bootstrap` command above (absolute `nix` path, tunnel open).
   nix-darwin renames `/etc` files whose content it recognises (those from the Lix
   installer, including `/etc/nix/nix.custom.conf`) to `*.before-nix-darwin` and
   stops on any other, listing them. Rename each listed file the same way
   (`sudo mv FILE FILE.before-nix-darwin`) after checking it holds nothing needed,
   and run the command again. nix-darwin adds `run` to `/etc/synthetic.conf` and
   creates `/run` without a reboot.
5. **Shadowing files**: move `~/.tmux.conf` (tmux reads it instead of
   `~/.config/tmux/tmux.conf`) and `~/.gitconfig` (it overrides the Home Manager git
   config) out of the way. Files Home Manager itself replaces are moved to
   `~/.local/state/home-manager/backups/<time>/`, not deleted: on this Mac
   `~/.ssh/config`, `~/.config/starship.toml`, `~/.config/jj/config.toml`,
   `~/.config/kitty/kitty.conf` and the nushell `env.nu` and `config.nu` under
   `~/Library/Application Support/nushell`. Compare `~/.ssh/config` with the Home
   Manager one before activating, and carry over any Mac-only host entries.
6. **Login shell**: `chsh -s /run/current-system/sw/bin/nu` (the Mac host puts
   nushell in the system profile so this path exists; sshd refuses every login,
   key or password, while the login shell is missing). The current login
   shell `/opt/homebrew/bin/nu` is a hand-written wrapper that runs
   `/opt/homebrew/bin/fish --login` (Homebrew has no nushell installed), so this
   switches from fish to nushell. Delete the wrapper after a new login works.
7. **Tailscale login**: `sudo tailscale up --hostname=mac-mini`, then check that the
   laptop reaches `mac-mini`. A terminal opened before activation lacks
   `/run/current-system/sw/bin` on PATH; open a new one or use the full path.
8. **Homebrew duplicates**: `brew uninstall gnupg pinentry poppler colima lima
   lima-additional-guestagents docker`, so only the Nix gpg-agent talks to the
   YubiKey and only the Nix colima runs. `poppler` goes too because it depends on
   gnupg (through gpgme); Nix has `poppler-utils`. `docker-buildx` stayed
   then; the Homebrew step below removes it. The Nix colima reuses `~/.colima/default`; if its lima
   version differs, recreate the VM once.
9. **Check**: `bun --version`, `nu --version`, `gpg --card-status` with the
   YubiKey, `docker info` once colima is up, `which go uv` (Homebrew still on
   PATH), and `just deploy` again as a no-op.

### Homebrew step

Everything Homebrew installed goes. Two of them need the Nix side first: the
JetBrains Mono Nerd Font now comes from Home Manager, and the Nix cloudflared
replaces the Homebrew daemon.

Done on 2026-12-12, with the Nix connector serving the tunnel
(`Registered tunnel connection` in `/var/lib/cloudflared/cloudflared.log`, which
only root can read) before the Homebrew daemon was booted out. What is left of the
old connector is its token directory,
`sudo rm -rf "/Library/Application Support/com.cloudflare.cloudflared"`, and the
rollback scripts from the DNS experiment (`~/cf-dns-rollback.sh`, the plist backup
inside that directory).

- casks: `codex codexbar google-chrome graalvm-jdk@21 kitty oxiclean` and
  `font-jetbrains-mono-nerd-font` (the font is in `modules/home/shell/kitty.nix`
  for darwin; NixOS gets it from `nixos/core/fonts.nix`).
- hand-installed apps: `Android Studio.app`, `CC Switch.app`, `Firefox.app`,
  `Visual Studio Code.app`, `WeChat.app` (Nix already installs Firefox and Chrome).
- formulae Nix already provides: `bash btop direnv fastfetch fd fish git jj node
  pnpm pandoc ripgrep rustup sops starship tmux typst haskell-stack deno`.
- formulae with no use here: `go graalvm openjdk openjdk@17 openjdk@21 openjdk@25 r
  qemu uv gemini-cli opencode d2 plantuml docker-buildx v2raya v2ray-rules-dat` and
  the rest (`zeroclaw summarize sherlock memo merve mole tala remindctl gogcli space
  wireguard-go wireguard-tools lazygit fzf ncdu yt-dlp`). Removing Homebrew's
  `docker-buildx` removes `docker buildx`; nixpkgs has `docker-buildx` for
  aarch64-darwin if it is needed again.
- the frp client: `sudo launchctl bootout system/com.frp.frpc`, then delete
  `/Library/LaunchDaemons/com.frp.frpc.plist` and the whole `/Users/glom/frp`
  directory (the 0.72.0 binary, its tarball, `frpc.toml` and the old logs); the Nix
  daemon in `frpc.nix` takes over, with the token from `secrets/hosts/macmini.yaml`.
- the tunnel connector, **only once the Nix daemon carries the tunnel**: check
  `sudo launchctl print system/org.nixos.cloudflared` (state `running`) and
  `curl -fsSI --max-time 10 https://mac.route.glomzzz.com/` from the laptop, then
  `sudo launchctl bootout system/com.cloudflare.cloudflared`,
  `brew uninstall cloudflared`, and delete
  `/Library/Application Support/com.cloudflare.cloudflared` (the old token file).
  Doing it in the other order leaves the tunnel down with no connector at all.

The existing colima VM uses `vmType: vz` (macOS Virtualization.framework), so
removing `qemu` does not affect it. `brew uninstall` refuses to remove a formula
another installed formula depends on, so remove the top-level formulae first and let
`brew autoremove` drop the orphaned libraries afterwards.

## Checks from Linux

- `just check-mac` evaluates the Mac system. `just update` and `just upgrade NAME` run
  it when they finish. It catches evaluation errors only: whether a package
  compiles on macOS shows on the Mac.
- `just update-pkgs update PKG`: after the package builds on Linux and passes its
  gate, update-pkgs evaluates it for `aarch64-darwin` (packages without macOS
  support are skipped) and reverts the update if that fails. For packages that pin a
  download per platform (`pkgs/by-name/bun/package.nix`), it first downloads the other platforms'
  files at the new version and replaces their hashes.
