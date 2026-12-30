# Repository structure

This file says where each kind of thing lives and where a new file goes. [packaging.md](packaging.md) covers the package rules; [AGENTS.md](../AGENTS.md) is the short version for coding agents.

The layout below is the target. The repository is moving to it in phases, and [Migration status](#migration-status) says which parts are done. Until a row is done, the old location applies and the old README description is still true.

## Layout

```text
flake.nix  flake.lock  Justfile  README.md  AGENTS.md
cachix.nix  cachix/        written by `cachix use`; leave them in place
docs/                      documentation, one topic per file
hosts/
  nixos/zephyrus/          the Zephyrus laptop: only what is specific to this machine
  nixos/geekpro/           the GeekPro-17IRR desktop: only what is specific to this machine
  darwin/macmini/          the Mac mini: only what is specific to this machine
hardware/
  common/                  hardware-independent modules every hardware directory imports
  zephyrus/                boot, disk, GPU, kernel, firmware guard
  geekpro-17irr/           GeekPro desktop: boot, disk, GPU
modules/
  shared/                  NixOS and nix-darwin, one entry point: modules/shared/default.nix
  nixos/                   core, desktop, programs, security, services
  darwin/                  nix-darwin services and settings
  home/                    Home Manager, every host; linux.nix adds the Linux-only parts; services/
overlays/                  default.nix composes the overlay; one file or directory per concern (nushell/, yubikey-touch-detector/)
pkgs/
  by-name/<name>/package.nix   one package per directory, with its patches and sources
  default.nix              the overlay: finds every by-name directory
  variants.nix             packages whose package.nix needs arguments
lib/                       Nix helpers (mkNuDerivation, writeNuApplication)
scripts/                   tools that a person runs by hand
tests/                     tests, one directory per area, each with run.nu; default.nix wires the self-contained ones into the flake's checks
dotfiles/                  program configuration linked from the working tree
users/                     the user's account and keys
assets/                    images
```

## Where does a new thing go?

1. **Logic that does not depend on the platform** (option declarations, rendering a profile, building a manifest): `modules/shared/<topic>/`. The platform's wrapper around it (a systemd unit, a launchd daemon) goes in `modules/nixos/services/` or `modules/darwin/`.
2. **NixOS only**: `modules/nixos/{core,desktop,programs,security,services}`.
3. **nix-darwin only**: `modules/darwin/`.
4. **Home Manager**: `modules/home/` when it works on both platforms. Linux-only modules and packages are imported from `modules/home/linux.nix`; a package that macOS cannot build never goes in the shared package list (`modules/home/programs/cli/packages.nix`), because `just check-mac` fails on it. Linux-only command-line packages go in `modules/home/programs/cli/linux.nix`.
5. **One machine only**: `hosts/<platform>/<machine>/`, at the same relative path as the module it extends (`nixos/...`, `home/...`). A shared module never branches on the host name.
6. **Hardware**: `hardware/`. A host imports the hardware directory of its machine.
7. **A package or an overlay**: see [packaging.md](packaging.md).
8. **A script**: next to the module that runs it. `scripts/` is only for tools a person runs by hand (deploy, signing, update, secret helpers).
9. **A patch**: next to the package or module that applies it. There is no top-level `patches/`.
10. **A program's configuration file**: `dotfiles/<program>/`, linked by `modules/home/dotfiles/`. No Nix logic in `dotfiles/`; the Nix module installs the program and the file configures it.
11. **A test**: `tests/<area>/run.nu`, and an entry in `tests/default.nix` (the flake's `checks`) if it needs neither a built artifact nor a live session. The others say how to run them in their header.
12. **Documentation**: `docs/<topic>.md`, in English, one topic per file. Link it from README.md.

## Conventions

**Shared and platform modules.** A module in `modules/shared/` must evaluate on NixOS and on nix-darwin. It contains no `systemd.*` and no `launchd.*`. It declares options and computes values; the NixOS and darwin wrappers read them. Options are named for the service, not for the host: `services.concord`, not `services.macmini-concord`. The host decides with `enable`.

**Imports.** A directory's `default.nix` only lists the files and directories next to it. Hosts import `modules/shared` once, not each file in it. Prefer importing a directory to reaching into another directory's files.

**Hosts.** `hosts/<platform>/<machine>/default.nix` lists what the machine runs and sets values that only it has (addresses, outputs, enable flags). Reusable logic does not stay in a host directory.

**Overlays.** `overlays/default.nix` is the only overlay the flake exports and both hosts use. Each file in it is one concern with a header that says why it exists.

**Flake.** Every input has a comment that says why it is there. Inputs follow the main `nixpkgs` unless the comment gives a reason not to (selector4nix keeps its own so that its cache entries match). A pinned revision states the condition for removing the pin. The flake exports `packages`, `overlays`, `checks`, `devShells`, `formatter` and the `update-pkgs` app. Nix only sees files that Git tracks; in this colocated jj repository any jj command snapshots a new file, which is enough.

**Names.** Files are lower-case with hyphens, one concern each. A Nushell script is `name.nu` next to the Nix file that wraps it.

**Comments.** Explain why, in full sentences, in English. A comment that names a measurement says what was measured.

**Secrets.** No plaintext key, token, password or PIN in any file. Encrypted values live in the private `nixos-secrets` flake; see [secrets.md](secrets.md).

## Migration status

Each phase is approved separately and ends with both hosts evaluating (`just check-mac` for the Mac mini). A change that only moves files must leave both hosts' toplevel derivation paths unchanged.

| Phase | Content | Status |
|---|---|---|
| 0 | `docs/packaging.md`, `docs/structure.md`, `AGENTS.md` | done |
| 1a | `pkgs/by-name/` with discovery (`pkgs/default.nix`, `pkgs/variants.nix`), update-pkgs reads the new layout, flake `packages` exports every available package | done |
| 1b | Merged into phase 2 (S1): the helper needs a home in `lib/` and the same edits to every caller | merged |
| 1c | Removed the copies of nixpkgs packages that had caught up (jujutsu, frp, wivrn, logisim-evolution). bun, wechat, cloudflared, cloudflare-warp, metacubexd and zotero stay because they differ on purpose or are newer | done |
| 2 | Move shared logic into `modules/shared/`: Nix settings, login shells and sops host key (step 1), tailnet-serve manifest and Plannotator Inbox options (step 2), mihomo and concord profile (step 3), `pkgs.writeNuApplication` in place of the per-file `nu-application.nix` imports (step 4), `overlays/default.nix` with one file per override and the shared entry point `modules/shared/default.nix` (step 5; `docker.nix` and `selector4nix.nix` stay with each platform's wrapper, see the header of `modules/shared/default.nix`) | done |
| 3 | `modules/services/*` into `modules/nixos/services` and `modules/home/services` (3a, done), the Mac mini modules that hold no value of that machine into `modules/darwin/` (3b, done; `cloudflared`, `frpc` and `plannotator-inbox` stay in the host directory because they hold its sops file, tunnels and LAN address), the patched nushell build and the `yubikey-touch-detector` override into `overlays/` (3c, done; the second is now a real overlay), scripts and patches next to their users (3d, done; `scripts/` keeps only the tools a person runs by hand), Concord as the only proxy core on both hosts, with `services.concord` declared once for both (3e, done; mihomo is kept only to render and check the iPad profile) | steps 3a to 3e done |
| 4 | Flake inputs and outputs (`checks`, `devShells`), tools and package replacements | 4a (inputs), 4b (`devShells`, `checks`, locked gitleaks), 4c (nixfmt through treefmt), 4d (package additions and replacements) and 4e (`niri-flake` input dropped) done |
| 5 | Replace swaylock-effects with hyprlock, applied directly without a VM trial: the `hyprlock` PAM service, `lock-screen.nu` (starts hyprlock as its own user unit and waits for niri to set the logind LockedHint), the YubiKey touch notification, `dotfiles/hyprlock/hyprlock.conf` and `tests/yubikey-pin` | done in the repository; superseded by phase 6 |
| 6 | Replace Waybar, hyprlock, and swaync with Quickshell: `modules/home/desktop/niri/quickshell.nix` and `quickshell/` helpers (`shell-*`), `dotfiles/quickshell/` desktop shell (native `org.freedesktop.Notifications`, high-refresh motion tokens/`AnimatedPopup`, Spotlight launcher, clipboard history, system monitor with `Sparkline` charts, fullscreen power overlay, volume/brightness/mic OSD, and `fuzzel` IPC fallbacks in `app-launcher`/`clipboard-history`), `dotfiles/quickshell/lock/` native SDDM-matched lock screen with entrance/tactile animations, `quickshell-lock` PAM service and YubiKey touch marker, updated `lock-screen.nu` and `tests/yubikey-pin`, removed `waybar`, `hyprlock`, and `swaync` configs (`libnotify` kept for `notify-send`) | done in the repository; takes effect after the next deploy |
