# Dotfiles

Program configuration is versioned in this repository under `dotfiles/`. Home Manager links each program into `$HOME` from `modules/home/dotfiles/default.nix` (every host) and `modules/home/dotfiles/linux.nix` (Linux only), so an edit to a linked file takes effect without a rebuild. The links point into `~/nixos-config/dotfiles`, so every host needs a checkout there. Files that a program rewrites itself are not linked; see [Settings that programs rewrite](#settings-that-programs-rewrite).

## Layout

- `dotfiles/agy/`: individual Antigravity CLI customizations under `~/.gemini/config/` (see [Antigravity CLI](#antigravity-cli)).
- `dotfiles/pi/agent/`: pi agent configuration, linked to `~/.pi/agent`. `.gitignore` is default-deny: only the listed files are tracked. `settings.json` and `AGENTS.md` are local; see below. `models.json.tmpl` is a compatibility symlink for hosts still running the previous renderer.
- `dotfiles/shared/models.json.tmpl`: the single model list for Pi and Codex. `dotfiles/codex/profile.toml.tmpl` is the template for each Codex profile.
- `dotfiles/codex/`: linked to `~/.codex`. `.gitignore` is default-deny: `config.toml`, `hooks.json`, `prompts/` and `rules/` can be tracked; `auth.json`, history, sessions and databases stay local. The first switch moves an existing `~/.codex` here (`modules/home/dotfiles/codex-migrate.nu`); quit Codex first. On a second host, a tracked `config.toml` wins and the local one is kept as `config.toml.before-link`.
- `dotfiles/cortexkit/`: `magic-context.jsonc`, default-deny `.gitignore`, linked to `~/.config/cortexkit`.
- `dotfiles/plannotator/`: `settings.json` only, default-deny `.gitignore`. It holds the synced settings, merged into the local `~/.local/share/plannotator/config.json`. The rest of that directory is runtime data (inbox, drafts, plans, history, logs) and is never tracked.
- `dotfiles/<program>/`: one file or small set per program. `modules/home/dotfiles/default.nix` links kitty, less, starship, tmux, zellij and nushell (`config.nu`, `vterm.nu`, `functions/`; the motion key lines are generated from `dotfiles/motion/keys.json`, see [motion keys](motion-keys.md)) on every host. `modules/home/dotfiles/linux.nix` links foot, fuzzel, celluloid, niri, and `quickshell` (desktop shell, notifications, and lock screen) on Linux only. The Nix module installs the program only; its settings live in the file.
- `dotfiles/emacs/`: linked to `~/.config/emacs`. `dotfiles/nvim/`: deferred, not in this repository yet.

## Settings that programs rewrite

Plannotator and pi write their settings files themselves, mixing settings with state. Each host keeps those files local and writable, and the checkout holds only the shared part:

| Checkout | Local file on each host |
|---|---|
| `dotfiles/plannotator/settings.json` | `~/.local/share/plannotator/config.json` |
| `dotfiles/pi/agent/settings.shared.json` | `~/.pi/agent/settings.json` |
| `dotfiles/shared/AGENTS.md` | `~/.pi/agent/AGENTS.md` and `~/.codex/AGENTS.md` |

`dotfiles-sync` (`modules/home/dotfiles/sync.nu`) connects them:

- `dotfiles-sync apply` merges the checkout into the local files. Home Manager activation runs it, and it can be run by hand after `jj` brings in changes.
- `dotfiles-sync` alone lists synced keys whose local value differs from the checkout.
- `dotfiles-sync pull` copies local changes of synced keys into the checkout, ready to commit.

The top-level keys of a tracked JSON file are the synced ones. To sync another setting, add its key to the tracked file with any value, then run `dotfiles-sync pull`.

The merge is three-way against the copy applied last (`~/.local/state/dotfiles-sync/`): a local change stays until the checkout changes the same value, and then the checkout's value wins with a notice.

The local `AGENTS.md` files are the shared text followed by the block Plannotator writes on that host. Edit the shared text in `dotfiles/shared/AGENTS.md`; other text in a local file is replaced, with a copy kept beside it as `AGENTS.md.bak`.

## Antigravity CLI

Home Manager links `rules/`, `skills/`, `agents/`, `plugins/`, `sidecars/`, `AGENTS.md`, `GEMINI.md`, `hooks.json`, `mcp_config.json`, `skills.json` and `plugins.json` by name from `dotfiles/agy/`. Neither `~/.gemini/` nor `~/.gemini/config/` is a link. Before the first switch on each host, back up and compare any existing targets and merge portable customizations into the checkout. Home Manager can back up conflicts, but does not merge directories.

Add Markdown rules and agents directly. New skills, plugins and standalone UI sidecars appear in `jj status` without an allowlist. In these three directories the only agy-specific exclusion is `node_modules/` at any depth. Review new files for secrets, nested repositories and platform-specific binaries before committing. Built-ins such as Swarm come with agy. Their preferences stay in local `config.json`, which can also hold permission grants.

Use commands on `PATH` (including `plannotator inbox mcp`) in hooks and MCP registrations. Do not add credentials to linked files: `.gitignore` cannot protect an already tracked file. For a secret-bearing server, replace the direct link with a runtime file rendered from [sops secrets](secrets.md) first. Login state, `settings.json`, projects, logs and caches stay outside the checkout.

## Rules

- Never track credentials, sessions, caches, or installed packages. Runtime data stays in ignored paths.
- Credentials live in the private `nixos-secrets` repository. See `docs/secrets.md`.
- Run `just scan-jj` before `jj commit`: it scans the working-copy change, or any revision or range (`just scan-jj 'master..@'`). There is no git hook: this repository uses jj, which runs no hooks and stages nothing in git. `just scan-secrets` scans the whole history. Both use the gitleaks of this flake's locked nixpkgs.
- `.gitleaksignore` lists only reviewed false positives. Add an entry only after checking the value is not a secret.

## Scan status

- `scan-secrets` on this repository: one false positive (public OpenPGP fingerprint), ignored.
- The emacs configuration repository has committed pi runtime state (`.pi/fabric/mesh/state.json`, commits `26f84fa`, `338e237`). It is excluded from the dotfiles import, but remains in that repository's public history. Its values are unclassified and need review before the rotation step.

## Model credentials

`secrets/shared/apikey.yaml` in `nixos-secrets` groups keys and base URLs by service. `modules/shared/sops-pi.nix` maps those fields to the existing runtime names used by Pi and Codex. See [the credential mapping](secrets.md#model-provider-credentials).

## Shared models for Pi and Codex

Edit `dotfiles/shared/models.json.tmpl` in the host's checkout. The same renderer reads it once and writes Pi's list and one Codex profile and catalog per `sub2api-` provider. Linux watches both templates with `pi-render-secrets.path`; macOS uses launchd `WatchPaths` and refreshes every five minutes as a fallback. Both run at login. After a refresh, start a new client session. Adding or removing a model in an existing group needs no system rebuild. A new provider needs its own SOPS key and activation for its Home Manager link.

Use `codex -p sub2api-openai`, `codex -p sub2api-claude`, `codex -p sub2api-minimax` or `codex -p sub2api-opencode-go`. The first model in a group is its default. `/model` switches within that group. `~/.codex/<group>.config.toml` links to the private runtime directory (`$XDG_RUNTIME_DIR/pi/codex` on Linux, `~/.local/state/pi/codex` on the Mac). Codex reads the group's key on demand. Plain `codex` uses `sub2api-openai`: `/etc/codex/config.toml` links to that profile (`modules/shared/codex-default.nix`), so it takes effect after a system switch. Settings in `~/.codex/config.toml` override it. The Plannotator Inbox starts `codex app-server` with `model_provider="openai"` (`modules/shared/plannotator-inbox/serve.nix`), because voice input needs the ChatGPT token from `codex login`.

## Pi provider APIs

Use `"api": "openai-responses"` wherever a provider or model supports the OpenAI Responses API, instead of `openai-completions`. sub2api's chat-completions conversion can fold replayed reasoning into literal `<thinking>` content; native Responses keeps reasoning in thinking blocks with signatures.

Current assignment in `dotfiles/shared/models.json.tmpl`:

- `sub2api-openai` and `sub2api-opencode-go` use `openai-responses` at provider level.
- `skillw` keeps `openai-completions` as its provider default; `gemini-4-carbon`, `gemini-4-hydrogen`, `gemini-4-neon` and `gpt-6.2-sol` override `"api": "openai-responses"` per model. `gemini-4-argon` stays on `openai-completions`.
- `sub2api-claude` and `sub2api-minimax` stay on `anthropic-messages` for their Anthropic endpoints.

Pi uses `sub2api-opencode-go/deepseek-v4.1-flash` first. On a transient error or exhausted quota before content arrives, `extensions/deepseek-fallback` tries the same model once through `sub2api-minimax` with that group's credentials. It does not switch the session default, replay partial output, or reroute cancellations and invalid requests. Magic Context's historian lists MiniMax Flash before its existing Sol fallback. Codex exposes Flash in both profiles; it does not load Pi extensions.
