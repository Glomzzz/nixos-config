# Motion rules

Cursor motion and clipboard keys in the programs under nixos-config that bind them. The keys
are shared through `dotfiles/motion/keys.json`: each action names its keys per state, and each
program maps the action to its own command. There are no modes: Emacs, nushell, and pi use one
layout, and Vim's states are gone.

## Shared key file

`dotfiles/motion/keys.json` has two states: `default` (every program) and `completion` (the
candidate lists).

| Action | Default key | Emacs command | nushell | pi |
| --- | --- | --- | --- | --- |
| `char-left` / `char-right` | `C-h` / `C-l` | `backward-char` / `forward-char` | `MoveLeft` / `MoveRight` (keeps the selection) | cursor |
| `line-down` / `line-up` | `C-j` / `C-k` | `next-line` / `previous-line` (candidates while a list is live) | `MoveLineDown` / `MoveLineUp` (keeps the selection) | cursor |
| `word-backward` / `word-forward` | `M-h` / `M-l` | `backward-word` / `forward-word` | `MoveWordLeft` / `MoveWordRight` | cursor |
| `paragraph-backward` / `paragraph-forward` | `M-k` / `M-j` | `backward-paragraph` / `forward-paragraph` | `__motion_paragraph_*` (host command) | cursor |
| `line-start` / `line-end` | `C-a` / `C-e` | `move-beginning-of-line` / `move-end-of-line` | `MoveToLineStart` / `MoveToLineEnd` | cursor (end is past the last character) |
| `buffer-start` / `buffer-end` | `M-<` / `M->` | `beginning-of-buffer` / `end-of-buffer` | `MoveToStart` / `MoveToEnd` | cursor |
| `clear` | `C-g` | none (`C-g` is `keyboard-quit`) | `CollapseSelection`, then `Clear` | clears the text when there is any |
| `quit` | `C-q` | `kill-current-buffer` (asks before losing changes) | `__motion_quit` (exits when the line is empty) | quits when the prompt is empty |
| `completion-next` / `completion-previous` | `C-j` / `C-k` (completion) | Vertico and Corfu | none | none |

Program code: Emacs reads the file in `modules/feat/editing/keys.el`; nushell's binds are written to
`dotfiles/nushell/motion-keys.nu` by `dotfiles/motion/gen-motion-binds.nu`, and its host commands are in
`dotfiles/nushell/motion.nu`; pi generates `shared-actions.ts` with `gen-shared-actions.ts`. After
editing `keys.json`, run `keys-reload`. It regenerates the pi and nushell files, reloads Emacs, and says
when pi needs a restart. New nushell shells need no rebuild.

Checks: `config-test/shared-motion-keys-bind-their-commands` and
`config-test/completion-keys-match-the-shared-file` (`dotfiles/emacs/tests/`), and
`test/defaults.test.ts` in the pi extension, Nix sees only git-tracked files, so `git add` a new file before a rebuild.

## Rules

1. No modes. Every buffer and prompt uses the same keys.
2. Emacs: the motion keys win over a mode's own key on the same chord (they sit in an
   emulation keymap). They are off in terminal buffers (`vterm`, `term`, `comint`, `eat`),
   which keep their keys for the shell, and in the minibuffer, whose completion keys win.
3. Shift on a motion key selects, in Emacs, nushell, and pi's prompt: `C-S-h`, `C-S-j`, `C-S-k`,
   `C-S-l`, `C-S-a`, `C-S-e`, `M-H`, `M-J`, `M-K`, `M-L`. A plain motion key keeps the selection
   in each. Shift on an active selection extends it. In nushell, C-c (copy), C-x (cut), C-v (paste,
   which replaces it), and C-g end it; in pi, C-c, C-x, and C-g end it.
4. `C-g` aborts in Emacs (`keyboard-quit`, which also deactivates a selection). In pi and nushell
   `C-g` ends an active selection; without one it clears the prompt or the line.
5. `C-q` quits the current thing: it kills the buffer in Emacs, and in pi and nushell it quits
   when the line is empty and does nothing when there is text. In the minibuffer `C-q` clears
   the input when it has text and aborts the prompt when it is empty.
6. `C-S-q` quits Emacs, and asks before losing changes.
7. Copy, cut, paste, undo, and redo keep their keys: `C-c` copy, `C-x` cut, `C-v` paste,
   `C-z` undo, `C-S-z` redo.
8. Leader keys in Emacs are under `C-SPC`. Help is under `<f1>`.
9. Emacs `C-e` and `C-y`: `C-e` is line end, and `C-y` is unset.
10. Commit and abort prompts in wdired and other buffers use `C-SPC C-c` and `C-SPC C-k`.

## Completion lists

| Key | Vertico (minibuffer) | Corfu (in-buffer popup) |
| --- | --- | --- |
| `C-n` / `C-p` | Next and previous candidate | Next and previous candidate |
| `C-j` / `C-k` | Next and previous candidate | Next and previous candidate, while the list is live; otherwise a line |
| `RET` | Submits the candidate or input | Inserts the candidate |

Corfu's keys apply only while its popup is shown.

## Exceptions and gaps

- Emacs terminals keep their keys: vterm sends `C-h` and `C-j` to the shell, and the
  motion layer is off in `term`, `comint`, and `eat`.
- Emacs and nushell: a plain motion key keeps the selection. In nushell, C-c copies the selection
  and ends it, and C-x cuts it. With no selection, both do nothing. C-v replaces the selection
  in nushell; kitty sends C-v to nushell only at its prompt, and pastes everywhere else itself.
- nushell: the shared keys replace nushell's default bindings on the same keys. `C-h` moves left, so
  a terminal that sends `^H` for Backspace loses that delete. Backspace (DEL) still deletes.
- pi: Escape goes to pi, so it interrupts a running agent and does nothing else. `C-a` and
  `C-e` move the cursor. Undo and paste are pi's own. Its selection is pi's own code, not the
  editor's, so it highlights the selection itself.
- The motion keys are checked in batch Emacs and in a pseudo-terminal for nushell. Check each key
  in a live kitty session after a restart, because kitty's Ctrl+Shift keys need the kitty
  keyboard protocol.

## Other programs

| Program | Config | Motion keys | Status |
| --- | --- | --- | --- |
| Emacs | `dotfiles/emacs/modules/feat/editing/keys.el` | Shared keys above, in an emulation keymap | Follows the standard |
| nushell | `dotfiles/nushell/` (`motion-keys.nu`, written by `dotfiles/motion/gen-motion-binds.nu`) | Shared keys above, in nushell's keybindings | Follows the standard; new shells need no rebuild |
| pi prompt | `dotfiles/pi/agent/extensions/modal-editor/` | Shared keys above | Follows the standard; see the gaps above |
| pi transcript | `dotfiles/pi/agent/extensions/transcript/` | The shared motion keys above; arrow keys and the search keys (`SPC s s`, `C-n`/`C-p` for matches) are the viewer's own | Follows the standard |
| tmux copy mode | `modules/home/programs/cli/programs.nix` (`keyMode = "vi"`) | Vi copy mode | Not changed; it does not read `keys.json` |
| niri | `modules/home/desktop/niri/settings.nix` | Window and column focus | Focus keys, not text motion; not changed |
| kitty | `dotfiles/kitty/kitty.conf` | Copy and paste only; `C-v` goes to nushell at its prompt | No motion keys; `kitty_mod+e` normal-state line removed |
| foot | `modules/home/shell/foot.nix` | Search and font | No motion keys; no change |
| less (pager) | `programs.cli` | Vim keys | No change |
| JetBrains | `modules/home/programs/dev/editor/jetbrains.nix` | None | None |

## Mode-local keys

- **Dired:** `h` goes to the parent folder and `l` opens the folder or file on the row. Dired
  is read-only, so the plain keys are free there; `i` enters wdired, and `C-SPC C-c` and
  `C-SPC C-k` commit and abort.
- **Dirvish and PDF reader:** their own keys are described in their feature files.
- **Chinese words (`cns-mode`):** `M-f` and `M-b` are not motion keys, so `cns-mode` keeps
  them in buffers where it runs.
