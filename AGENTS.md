# AGENTS.md

Instructions for coding agents in this repository. People should start with [README.md](README.md). These rules add to the user-level agent instructions; they do not replace them.

## Read before you change anything

- **Layout and conventions:** [docs/structure.md](docs/structure.md). You **must** read it and follow it before you add, move or rename any file, and before you decide where new code goes. It describes the target layout and says, per migration phase, which parts are already done. Until a phase is done, the old location applies.
- **Packages and overlays:** [docs/packaging.md](docs/packaging.md). You **must** read it, together with docs/structure.md, and follow it before you create or edit anything under `pkgs/` or `overlays/`, or add any derivation that is not a one-off script in a module. If a task needs a rule broken, say so in the file header and in your summary.

## Commands

```nu
just build           # build this machine's system without activating it
just check-mac       # evaluate the Mac mini (it cannot be built here); run after any change to a shared module
just format          # nixfmt through treefmt, in place
just update-pkgs check [PKG]
just scan-jj [REV]   # credential scan of a jj revision's changes (default: the working-copy change)
nix flake check      # the self-contained tests under tests/ (Linux only)
nix develop          # a shell with just, nu, gitleaks, statix, deadnix and nixd
```

`just deploy`, `darwin-rebuild switch` and anything else that activates a system changes a real machine. Do not run them without the user's explicit approval, and treat each Mac mini deployment step as needing its own approval.

## Version control

- Use jj for every version-control operation, including throwaway clones and test commits. Do not run git commands for this.
- Commit messages are conventional commits with a scope: `type(scope): summary`, for example `fix(niri): restore the lock screen`, never `scope: summary` or `type: summary`. Use a type from `feat`, `fix`, `chore`, `docs`, `refactor`, `test`, `style`, `perf`, `build` or `ci`, and a scope naming the affected area (a host such as `geekpro` or `macmini`, a module or program such as `niri` or `plannotator`, a package, or `docs`). The summary is lowercase and imperative, without a trailing period.
- Create commits unsigned. Do not run `jj sign` and do not sign at commit time. Signing happens later in the `jj git push` flow through `jjsp`; an unsigned commit is the normal state before a push.
- Do not push. Before you propose or run a commit, sign or push, list the exact commits with a count and a revision range, and say whether a push is included.
- Do not rewrite signed commits, and keep the original author and committer dates when rewriting history.
- Nix evaluates only tracked files. A jj command such as `jj st` snapshots new files, which is enough; `git add -N` is not needed.

## Shell

The shell is Nushell. Use its structured commands for files and data, `^` before an external program whose name matches a Nushell command, and `out>`/`err>` for redirection. New helper scripts are `.nu` files, wrapped with `pkgs.writeNuApplication` (see docs/packaging.md).

## Verify before you say it is done

1. `just format` leaves no diff.
2. `just build` succeeds. For a change to a shared module or to a package that the Mac mini uses, `just check-mac` passes too.
3. A change that only moves files leaves the toplevel derivation path of both hosts unchanged. Compare before and after with `nix eval --raw .#nixosConfigurations.nixos.config.system.build.toplevel.drvPath` and `nix eval --raw .#darwinConfigurations.macmini.system.drvPath`, run through `scripts/with-github-token --`.
4. Mac mini results from evaluation are evaluation results. Do not report that something runs on the Mac when it has only been evaluated.

## Safety

- Secrets: never write a plaintext key, token, password or PIN to any file. Test output that touches a token prints only booleans or redacted text. WARP team tokens are typed by the user in their own terminal and never shared with an agent.
- Security-sensitive areas: the YubiKey PIN relay (`pkgs/by-name/yubikey-pin-relay`, `modules/home/programs/dev/yubikey-pin`) is not merged to main until the user's security review has passed, and the agent never merges it. The motion-remap daemon never logs, stores or prints key identities or typed text.
- Linux-only packages and programs go in `modules/home/programs/cli/linux.nix`, not in the shared `packages.nix`.
- Do not take over the existing macOS `glom` account in the nix-darwin configuration.
- Do not expose a service on the tailnet, or change a live host's serve configuration, without approval. Never use `tailscale funnel`.

## Documentation

All documentation is in English. A change that moves or renames something updates the docs that mention it in the same commit; `docs/structure.md` has the migration table.
