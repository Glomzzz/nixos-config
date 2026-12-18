# Dotfiles

Program configuration is versioned in this repository under `dotfiles/`. Home Manager links each program into `$HOME` from `modules/home/dotfiles/default.nix` (every host) and `modules/home/dotfiles/linux.nix` (Linux only), so an edit to a linked file takes effect without a rebuild. The links point into `~/nixos-config/dotfiles`, so every host needs a checkout there.

## Layout

- `dotfiles/pi/agent/`: pi agent configuration, linked to `~/.pi/agent`. `.gitignore` is default-deny: only the listed files are tracked. `models.json.tmpl` holds placeholders for the two provider base URLs.
- `dotfiles/cortexkit/`: `magic-context.jsonc`, default-deny `.gitignore`, linked to `~/.config/cortexkit`.
- `dotfiles/plannotator/`: `config.json` only, default-deny `.gitignore`, linked as one file to `~/.local/share/plannotator/config.json`. The rest of that directory is runtime data (inbox, drafts, plans, history, logs) and is never tracked.
- `dotfiles/<program>/`: one file or small set per program. `modules/home/dotfiles/default.nix` links kitty, less, starship, tmux, zellij and nushell (`config.nu`, `vterm.nu`, `functions/`; the motion key lines are generated from `dotfiles/motion/keys.json`, see [motion keys](motion-keys.md)) on every host. `modules/home/dotfiles/linux.nix` links foot, fuzzel, celluloid, swaylock, niri, and the waybar and swaync files on Linux only. The Nix module installs the program only; its settings live in the file.
- `dotfiles/emacs/`: linked to `~/.config/emacs`. `dotfiles/nvim/`: deferred, not in this repository yet.

## Rules

- Never track credentials, sessions, caches, or installed packages. Runtime data stays in ignored paths.
- Credentials live in the private `nixos-secrets` repository. See `docs/secrets.md`.
- Run `just scan-staged` before committing. `just hooks` installs the same check as a pre-commit hook. Both use the gitleaks of this flake's locked nixpkgs and scan what git has staged. Git runs the hook; jj does not, and jj stages nothing in the git index, so in this repository both scan nothing. To check changes made with jj, run `just scan-secrets` after the commit exists (it scans the whole history) until a jj-aware recipe is added.
- `.gitleaksignore` lists only reviewed false positives. Add an entry only after checking the value is not a secret.

## Scan status

- `scan-secrets` on this repository: one false positive (public OpenPGP fingerprint), ignored.
- The emacs configuration repository has committed pi runtime state (`.pi/fabric/mesh/state.json`, commits `26f84fa`, `338e237`). It is excluded from the dotfiles import, but remains in that repository's public history. Its values are unclassified and need review before the rotation step.

## Pi credentials

Provider keys and base URLs are stored under `pi` in `nixos-secrets` `secrets/shared/apikey.yaml`, which both hosts decrypt with their own SSH host key. `modules/shared/sops-pi.nix` installs them as sops secrets, and `modules/shared/pi-render-secrets.nu` renders `auth.json` and `models.json` into `$XDG_RUNTIME_DIR/pi` at login, with symlinks from `~/.pi/agent`. See `docs/secrets.md`.

## Pi provider APIs

Use `"api": "openai-responses"` wherever a provider or model supports the OpenAI Responses API, instead of `openai-completions`. sub2api's chat-completions conversion can fold replayed reasoning into literal `<thinking>` content; native Responses keeps reasoning in thinking blocks with signatures.

Current assignment in `dotfiles/pi/agent/models.json.tmpl`:

- `s2a-oai` and `s2a-opg` use `openai-responses` at provider level.
- `skillw` keeps `openai-completions` as its provider default; `gemini-4-carbon`, `gemini-4-hydrogen`, `gemini-4-neon` and `gpt-6.2-sol` override `"api": "openai-responses"` per model. `gemini-4-argon` stays on `openai-completions`.
- `s2a-cld` and `s2a-mnm` stay on `anthropic-messages` for their Anthropic endpoints.
