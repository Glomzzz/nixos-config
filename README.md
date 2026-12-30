# NixOS Configuration

This is a flake-based NixOS, nix-darwin and Home Manager configuration for the
`glom` user on three hosts: the Zephyrus laptop (`nixos`), the GeekPro-17IRR
desktop (`geekpro`) and the Mac mini (`macmini`). The configuration is assembled from small modules so
hardware, system features, services, and user programs have clear ownership.

## Layout

```text
hosts/nixos/shared.nix            NixOS settings shared by every Linux host
hosts/nixos/zephyrus/             Zephyrus laptop host; laptop-only sub-modules mirror modules/
hosts/nixos/geekpro/              GeekPro-17IRR desktop host; desktop-only sub-modules mirror modules/
hosts/darwin/macmini/             Mac mini (Apple M4) nix-darwin host
hardware/common/                  hardware-independent modules every hardware directory imports
hardware/zephyrus/                Zephyrus laptop hardware: boot, disk, GPU, kernel, DMI guard
hardware/geekpro-17irr/           GeekPro desktop hardware: boot, disk, GPU
modules/nixos/core/               baseline NixOS settings
modules/nixos/desktop/            login manager and niri compositor settings
modules/nixos/programs/           optional system integrations and tools
modules/nixos/security/           authentication and sops-nix wiring
modules/nixos/services/           system services
modules/darwin/                   nix-darwin services that no one machine owns (Docker, mihomo, Concord, ...)
modules/home/                     Home Manager programs and shell shared by every host
modules/home/linux.nix            Linux-only Home Manager modules (desktop, systemd units)
modules/home/services/            Home Manager services (linux.nix: Linux-only ones)
modules/shared/                   NixOS and nix-darwin settings: Cachix, Docker CLI, selector4nix, Tailscale
modules/shared/home-manager/      Home Manager wiring shared by NixOS and nix-darwin
users/glom/                       NixOS and Home Manager user entrypoints
pkgs/                             local package definitions and overlays
scripts/                          tools run by hand: deploy, signing, update, secret helpers
```

Where a new file goes is described in [docs/structure.md](docs/structure.md), which also tracks the
migration to a cleaner layout. The rules for packages and overlays are in
[docs/packaging.md](docs/packaging.md). Coding agents start from [AGENTS.md](AGENTS.md).

`flake.nix` names each host. `nixosConfigurations.nixos` (hostname `nixos`) is the
Zephyrus laptop, built from `hosts/nixos/zephyrus`. That file imports
`hosts/nixos/shared.nix`, which holds the shared NixOS modules, the user module, and
generated Cachix settings; the laptop's hardware in `hardware/zephyrus`; and the
laptop-only sub-modules beside it. The Home Manager bridge in
`modules/nixos/core/home-manager.nix` imports the shared wiring in
`modules/shared/home-manager`, which loads the user's Home Manager entrypoint
(`users/glom/home.nix`, the cross-platform `modules/home`), and adds the
Linux-only `modules/home/linux.nix`.

`nixosConfigurations.geekpro` (hostname `geekpro`) is the GeekPro-17IRR desktop. It
uses the same `hosts/nixos/shared.nix` entry and its own `hardware/geekpro-17irr`.
Its StepAI workstation configuration lives in `hosts/nixos/geekpro`; the StepAI
packages come from the private `shell-tools-nix` flake input, which follows the
main nixpkgs and is fetched over SSH from jihulab.com. See
[docs/stepai.md](docs/stepai.md).

`darwinConfigurations.macmini` (hostname `mac-mini`) is the Mac mini. It imports the same shared Home
Manager wiring and the cross-platform `modules/home`, but not `modules/home/linux.nix`.
This machine can only evaluate it; building and activating run on the Mac. See
[docs/macmini.md](docs/macmini.md).

Other machines can be built from their own flake, which consumes
`nixosModules.shared` and `nixosModules.hardware-common` from this one, so the
shared configuration stays in a single place.

## Hosts and hardware

Every machine is named in `flake.nix`; nothing is selected from the machine that
runs the evaluation. Evaluation is pure, so any x86_64-linux machine can evaluate
and build `nixosConfigurations.nixos`. `hosts/<platform>/<machine>/` describes what
a machine runs and imports `hardware/<machine>/`, which describes only its hardware.
New files must be tracked by git, or the flake will not see them.

Activation is guarded instead. `hardware/zephyrus/dmi-guard.nix` adds a pre-switch
check that reads `/sys/class/dmi/id`: unless `sys_vendor` is `ASUSTeK COMPUTER INC.`
and `product_name` contains `GU605` (the laptop reports `ROG Zephyrus G16
GU605MY_GU605MY`), `nixos-rebuild switch`, `boot` and `test` stop before
activating.

### Machine-specific sub-modules

A sub-module that only one machine uses lives under `hosts/nixos/<machine>/` at the
path of the shared module it extends: `nixos/...` for `modules/nixos/...` and
`home/...` for `modules/home/...`, services included (`nixos/services/...`,
`home/services/...`). The host's `default.nix` integrates them explicitly: NixOS
modules in `imports`, Home Manager modules in
`home-manager.users.${username}.imports`.

A whole sub-module moves out of `modules/` (Steam, VR, WiVRn, `gaming/`, battery
alerts on the laptop). A partial addition merges into a shared module (Android
Studio, Zotero, tailnet firewall rules, panel outputs). Shared modules do not
branch on the machine. Panel outputs are per machine:
`eDP-1` and its scale are laptop-only and live in the laptop's niri host config.

## Common commands

```bash
# Build without changing the active system (on the Mac mini: its darwin system)
just build

# Update all inputs, or one input (for example `just upgrade nixpkgs`).
# Both then evaluate the Mac mini with `just check-mac`.
just update
just upgrade nixpkgs
just check-mac

# Check or update pinned packages. An update also refreshes per-platform hashes and
# evaluates the package for aarch64-darwin (see docs/macmini.md)
just update-pkgs check
just update-pkgs update plannotator

# Format Nix files in place
just format

# nh (installed on both hosts; NH_FLAKE points at this repository) shows build progress and a closure diff.
# It does not add the GitHub token for the private input, so call it through the wrapper:
./scripts/with-github-token -- nh os build        # on the Mac mini: nh darwin build

# Apply the configuration (nixos-rebuild here, darwin-rebuild on the Mac mini; see docs/macmini.md)
just deploy

# Build through the local proxy (nothing is activated); --switch activates after confirmation
scripts/deploy.nu
scripts/deploy.nu --switch
```

`scripts/deploy.nu` builds the flake with the local `nixos-secrets` checkout
(`NIXOS_SECRETS_DIR`, default `~/nixos-secrets`) and routes both the client and
`nix-daemon` through the first working proxy.

`build` and `deploy` evaluate the flake and build the host; there is no separate
test or lint step. Review the generated system before running `deploy`.

The scripts under `scripts/` are wired into the NixOS and Home Manager modules.
Review them before changing them: some run as root and restart system services.

## Lifting a feature from a child config

Moving a feature from a child configuration (for example a separate host configuration)
into this repository (commit, push, child lock upgrade and removal, deploy) is
described in [docs/lift-feature.md](docs/lift-feature.md).

## Secrets

Encrypted SOPS files and evaluation-time personal metadata live in the private
`Glomzzz/nixos-secrets` flake. The public configuration consumes that flake but
never contains its source files. Machine secrets use OpenPGP operator access and
unattended host-age decryption. The separately enrolled YubiKey user PIN is a
host-age-only convenience exception: the laptop can recover it without the key,
so it removes independent PIN protection while retaining card touch checks.
User credentials use only the YubiKey-backed OpenPGP identity;
`user-credentials` explicitly unlocks them for a command or SMB connection. No
API tokens are automatically exported into shells. See [secret management](docs/secrets.md)
for commands and migration limits. Never add plaintext API keys, passwords,
private keys, or PINs to Nix files.

Commands that evaluate this flake need a GitHub token for the private input. Use
`just check`, `just build`, or `just deploy`; they pass the token only to the child
via `NIX_CONFIG`. The token comes from sops-nix: activation writes
`/run/secrets/nix/github-read-token` from `shared/token.yaml` in nixos-secrets,
decrypted with the host's own SSH key, so both hosts have it at boot.
`NIX_GITHUB_TOKEN_FILE` or a mode-0600
`${XDG_CONFIG_HOME:-~/.config}/nixos/github-read-token` file overrides it, and
without either the wrapper falls back to `gh`.
Use a fine-grained token restricted to read-only contents of `nixos-secrets`,
not the general administration credential. Home Manager activation removes
persistent access-token assignments from the unmanaged Nix user config without
copying their values. See [credential migration](docs/secrets.md#nix-private-input-credentials).
Do not put a token in `flake.nix`, Nix settings, or a committed environment file.

## Recovery generations

GC runs weekly and retains generations from the last 30 days. Before enabling
the new policy, use `just pin-known-good` on a verified running system to preserve
its store closure independently of age-based pruning. See
[recovery instructions](docs/recovery.md). Automatic hourly and boot-time Btrfs
snapshots are disabled after a metadata-full incident. Snapper remains available
for manual recovery, with daily cleanup of existing snapshots. These local
snapshots do not protect against disk failure or theft. An encrypted Restic/SFTP
backup to the Mac mini is configured, but its daily timer stays disabled until
credentials, destination storage, and a real restore have been verified. See
[backup provisioning and recovery](docs/backups.md).

## Network trust

Streaming/discovery ports are limited to Tailscale and explicitly approved home
NetworkManager profiles, not every network using private addresses. See
[network policy](docs/networking.md) before changing profiles or travelling with
the approved wired adapter.

## Laptop power and firmware

UPower reports low battery at 20%, critical at 10%, and requests hibernation at
3%; poweralertd sends desktop notifications. The existing swap partition is the
explicit resume device. After activation, save work and verify hibernate/resume
on AC power before relying on the emergency action. Neither swap nor the saved
hibernation image is encrypted. ASUS profile handling remains with asusd; no
second competing profile daemon is added.

fwupd supports `fwupdmgr get-devices` and `fwupdmgr get-updates`. Metadata may
refresh automatically, but firmware is not installed unattended. Review vendor
instructions, power requirements, dual-boot implications, and recovery options
before approving an update.

## Authentication

TTY1 shows SDDM's sddm-astronaut login screen with the desktop wallpaper,
Catppuccin Mocha colours, a clock and user/session selection. Password
authentication starts Niri and unlocks GNOME Keyring; other VTs remain recovery
shells. Sudo tries Howdy first, then the account password, then a YubiKey
touch. Screen unlocking shows the password prompt as soon as it locks: type the
account password and press Enter, or press Enter with no input to start Howdy,
with YubiKey touch as the last fallback. Camera failure never blocks a valid
password.
Set the existing Login keyring's password interactively to match the account
password; see
[authentication setup and recovery](docs/authentication.md) before activating.
Disk and swap encryption are not configured. Follow the separately approved
[migration gate](docs/encryption.md); no live storage conversion is part of
ordinary activation.

## Home Manager backups

When activation replaces an unmanaged file, its previous contents are moved to
`${XDG_STATE_HOME:-~/.local/state}/home-manager/backups/` in a unique timestamped
directory, preserving the path relative to your home. Rebuilds never prune these
backups or old `*.hm-backup` files. Review and restore or remove them manually.
Files declared with `force = true` bypass Home Manager's collision backups.

## Terminal Emacs

Kitty is the default terminal, with explicit Latin/CJK/emoji/icon fonts and
Emacs-friendly keyboard shortcuts. Editor commands (`EDITOR`, Git, sudoedit) use a
blocking TTY; desktop launchers and the Mod+Return, Mod+E, Mod+; (calc), and
Mod+' (mail) binds open GUI frames. `emc -c` requests one explicitly.
Foot remains available as a fallback.
See [terminal Emacs](docs/terminal-emacs.md) for mouse/clipboard integration,
optional image/PDF support, reserved terminal shortcuts, and GUI limitations.

## Quickshell

`modules/home/desktop/niri/quickshell.nix` is the entrypoint. Its sibling
`quickshell/` directory wraps the Nushell helpers (`shell-set-profile`,
`shell-idle-inhibit`, `shell-weather`, `shell-keyd-layer`, `shell-netspeed`);
see the [Quickshell layout](modules/home/desktop/niri/quickshell/README.md).
The QML desktop shell lives in `dotfiles/quickshell/` (providing
`org.freedesktop.Notifications`, animated popovers, Spotlight launcher with
calculator, clipboard-history viewer with image thumbnails, live system
monitor, fullscreen power overlay on `Mod+Shift+Escape`, and volume/brightness/mic
OSD), and the native lock screen lives in `dotfiles/quickshell/lock/`.
`app-launcher` and `clipboard-history` toggle Quickshell via IPC and fall back
to `fuzzel` when the shell is not running.

## Media playback

Celluloid is the graphical audio/video player and owns the media file defaults.
It embeds libmpv rather than installing a second standalone player. Its generated
`~/.config/celluloid/mpv.conf` retains safe hardware decoding, the high-quality
profile, and keep-open behavior. The old standalone `vo=gpu-next` and Vulkan
options are not carried over: Celluloid manages its embedded GTK render context.
MPRIS remains enabled for media keys and Quickshell through playerctld.

Rendering and hardware decoding still need a playback test after activation.

## Clipboard

QQ and WeChat remain native Wayland applications. `clipferry` bridges their X11
clipboard access with the Wayland clipboard, including text, images, and file
URIs, even when no X11 window has focus. It runs with the graphical session in
backstop mode alongside xwayland-satellite and cliphist; password-manager-hinted
offers are excluded. PRIMARY (middle-click) is left unchanged.

After deploying, check `systemctl --user status clipferry` and
`clipferry --oneshot-check`. Test copying text and an image from Firefox or a
terminal into QQ/WeChat and back. For failures, inspect
`journalctl --user -u clipferry` (clipboard payloads are not logged).

## Desktop Chinese input

Fcitx5 is started once by Home Manager's `fcitx5-daemon.service`; the
package's XDG autostart entry is masked and niri does not spawn another daemon.
Foot uses native Wayland text-input-v3. GTK3/4 apps, including PGTK Emacs, also
use text-input-v3 rather than the Fcitx GTK plugin, whose client-side popup can
flicker when repositioning. `GTK_IM_MODULE` is intentionally unset; GTK config
files retain Fcitx for X11/GTK2 apps. Qt5 keeps `QT_IM_MODULE=fcitx`.

The Catppuccin candidate theme uses generated PNG backgrounds with solid padding
inside the border, avoiding procedural-background artifacts in bundled Qt clients
such as WeChat. WeChat stays native Wayland; no application-wide rendering or IM
backend override is needed. After deploying a theme change, restart WeChat if its
client-side candidate window still shows the old background.

**Right Shift** is the only Chinese/English toggle. Ctrl+Space, preedit toggling,
input-method group cycling, clipboard, quick phrase, Unicode entry, and keyboard
hint shortcuts are unbound so they cannot intercept Emacs commands. In particular,
**Ctrl+;** (clipboard), **Ctrl+Alt+P** (toggle preedit), and **Ctrl+.**
(punctuation toggle) are unbound. Phono uses its own candidate navigation and
Fcitx's native punctuation settings; the former Rime-specific spelling,
navigation, and punctuation overrides no longer apply.

For shortcut-only changes, `systemctl --user restart fcitx5-daemon` reloads global
and addon settings together, clearing any stale in-memory shortcut bindings.
After deploying session environment changes, log out and back in to clear the old
session environment and start the single managed daemon. Save Emacs buffers before
logging out; Home Manager deliberately does not automatically restart a running
Emacs daemon.
Check `systemctl --user status fcitx5-daemon` and confirm `printenv GTK_IM_MODULE`
prints nothing. In Foot and Emacs, press **Right Shift**, type `nihao`, and select
`你好`; check that the Emacs candidate popup stays stable while typing and near
window edges. These need interactive testing.

Phono 0.2.0 is the Chinese input engine, with Pinyin as the default and Shuangpin
also available in the managed profile. Rime and its deployment hooks are removed;
existing personal Rime data is not deleted. The `phono-core` 0.2.0 runtime,
Beta01 RVQ96 model, and Base-v3 SQLite dictionary are packaged locally and wired
into Home Manager automatically. See [Phono setup](docs/phono.md) for method
selection, dictionary recall, and local inference settings.

## Dota 2 Chinese input

Keep `steam-game-laptop %command%` in Dota 2's Steam launch options (existing
arguments can follow it). For app ID 570 the launcher now uses the desktop
XWayland display instead of Gamescope, selects Fcitx and the X11 backend for
both SDL2/SDL3, and retains 2560×1600 fullscreen. Other games still use Gamescope.
Do not add another `gamescope` around Dota's command.

After deploying, reload Fcitx with `fcitx5-remote -r` and restart Dota 2. Open a
chat input, press **Right Shift**, type `nihao`, and select `你好`. No Ctrl+Space
fallback is configured. Check the modifier-only toggle, committing text, and the
candidate popup; these need an interactive in-game test, not just Nix evaluation.

## Development tools

General editors, shells, language toolchains, and command-line utilities are
installed through Home Manager under `modules/home/programs/`. Project-specific
dependencies should stay in the project's own flake or development shell so
they remain reproducible and do not enlarge the base system. The base C/C++
toolchain uses wrapped GCC/Clang; Emacs's internal libgccjit is not installed as
a command-line compiler. nix-ld libraries are exposed only through its dedicated
library path, not as an extra collection of executables on the system PATH.

Docker runs rootless in `glom`'s user manager with declarative subordinate ID
ranges and lingering enabled. The account is intentionally not in the
root-equivalent `docker` group. After switching from a previous rootful Docker
setup, rootful containers and volumes under `/var/lib/docker` are not visible to
the rootless daemon; migrate or export anything needed before relying on the
new daemon. `DOCKER_HOST` is set automatically for login shells. On the Mac mini,
Docker runs in a colima VM instead (see [docs/macmini.md](docs/macmini.md)).

### Ix codebase graph

`pkgs/by-name/ix/package.nix` pins the official Ix release bundle, including its native parsers
and Compass UI. `modules/home/programs/dev/ix.nix` installs the CLI through Home
Manager. Node.js 22 and command-line dependencies are provided by the package;
rootless Docker is configured through the system module and the user's manager.

After deploying, start the backend explicitly and map a repository:

```bash
ix docker start
ix map /path/to/repository
ix view
```

State stays in `~/.ix` (or `$IX_HOME`). The backend is downloaded and run by
rootless Docker on first start; it is not built by Nix. No containers are
started or MCP clients modified during activation. Update the version and hash
in `pkgs/by-name/ix/package.nix` and rebuild rather than running `ix upgrade`, which manages a
separate, non-Nix installation. Automatic upstream update notices are disabled
by default.
