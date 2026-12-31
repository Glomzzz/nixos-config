# StepAI workstation (GeekPro desktop)

The StepAI workstation configuration lives on the GeekPro-17IRR desktop (`nixosConfigurations.geekpro`)
in `hosts/nixos/geekpro`. The packages themselves are in the private `shell-tools-nix` flake, which
`flake.nix` consumes as the `shell-tools-nix` input (a package-only flake exporting packages and
`overlays.default`) and the geekpro host applies through `nixpkgs.overlays`.

`shell-tools-nix` supplies `aiknowledge`, `stepai-bootstrap`, `stepai-zp`, and `stepai-gcc11`
(the last built with `nixpkgs-gcc11` from the private flake's older nixpkgs input).

## Layout

- `hosts/nixos/geekpro/nixos/stepai/sops.nix`: sops-nix secrets and rendered templates.
- `hosts/nixos/geekpro/nixos/stepai/toolchain.nix`: the system toolchain packages and the
  `/opt/stepai/earth/cmd` PATH entry.
- `hosts/nixos/geekpro/nixos/programs/aiknowledge.nix`: the AI Knowledge desktop app.
- `hosts/nixos/geekpro/nixos/core/networking.nix`: the LAN ports for aiknowledge (8090, 1234,
  4173) and mihomo-android's qrcp (9001), plus the configured SSH ports.
- `hosts/nixos/geekpro/home/stepai/git-credential.nix` and `git-credential.py`: the Git
  credential helper.
- `hosts/nixos/geekpro/home/stepai/git-identity.nix`: the Git include and jj identity copy.
- `hosts/nixos/geekpro/home/stepai/toolchain.nix`: the GCC 11 Home Manager package with `hiPrio`.
- `hosts/nixos/geekpro/home/shell/ssh.nix`: the StepAI SSH include and the `stepai` host alias.
- `hosts/nixos/geekpro/home/programs/dev/databases.nix`: PostgreSQL 16 for shell-rsi-code.

## Secrets

Values come from the `nixos-secrets` flake (`secrets/hosts/geekpro.yaml` and
`secrets/users/glom.yaml`), never from this repository. Nix evaluation cannot read them, so
sops-nix exposes them at activation. The shared sops module sets geekpro's host file as the
default.

| Key | File | Used for |
| --- | --- | --- |
| `stepai.email` | `secrets/hosts/geekpro.yaml` | Git and jj commit identity |
| `stepai.git_host` | `secrets/hosts/geekpro.yaml` | SSH host alias and the credential helper |
| `stepai.server_ip` | `secrets/hosts/geekpro.yaml` | SSH server address |
| `stepai_jihu.username`, `stepai_jihu.pat` | `secrets/users/glom.yaml` | Git PAT for the credential helper |
| `stepai_zp.package_token` | `secrets/users/glom.yaml` | `zp` package registry (`stepai-bootstrap`) |

## SSH

`hosts/nixos/geekpro/nixos/stepai/sops.nix` renders the `stepai-ssh` template included by
`hosts/nixos/geekpro/home/shell/ssh.nix`.

- `stepai.server_ip`: `~/.ssh/id_ed25519`, agent disabled.
- `stepai.git_host`: `~/.ssh/jihulab`, agent disabled.
- Host alias `stepai` (the literal name you type, not the secret address): agent forwarding
  enabled.
- Every other host: the YubiKey OpenPGP public key from `nixos-config`.

## Git and jj identity

`stepai.email` is rendered into a Git include (`programs.git.includes`). jj has no include
support, so the same identity is copied to `~/.config/jj/conf.d/stepai.toml` at activation.

## Git credential helper

Git runs `stepai-git-credential get` for each HTTPS request. The helper answers only for the host
in `stepai.git_host`. It decrypts `stepai_jihu` through SOPS on each request, which needs the
YubiKey PIN and a touch. Nothing is written to Git config or to disk.

## Toolchain

- `stepai-zp`: the `zp` package manager. Its binary is pinned by hash, but Nix cannot fetch it
  without the package token. Add it once, from the directory that holds the extracted `zp` file:
  `nix-store --add-fixed sha256 zp`.
- `zx` discovers its `zx-*` subcommands on PATH. Bootstrap installs them together in
  `/opt/stepai/earth/cmd`. A deploy does not rerun bootstrap, so GeekPro also picks up all
  `zx-*` packages exported by the locked `shell-tools-nix` flake as fallbacks. No per-command
  entry is needed in the host configuration.
- `stepai-gcc11`: GCC 11 (`gcc`, `g++`, `c++`) from the private flake's `nixpkgs-gcc11` input,
  because nixos-unstable no longer packages it. Emacs prefers it for C/C++.
- `doxygen`, `flawfinder`: build-time tools that shell-tools declares.
- `stepai-bootstrap`: runs `zp get --source` over SSH with `~/.ssh/jihulab`, verifies each
  archive's sha256, and installs into `/opt/stepai` with `--install`:

  ```bash
  stepai-bootstrap [--install] [--install-only] [--shell-dir DIR]
  ```
  Run it as your user, never under `sudo`: `--install` escalates by itself, and
  `$HOME` holds the SOPS file, the `zp` cache and the token config.
