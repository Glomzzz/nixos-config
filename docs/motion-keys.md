# Motion keys

The cursor motion, selection, clear, and quit keys for every program in nixos-config that takes typed text, and the rules that keep them the same. The key table is `dotfiles/motion/keys.json`. To change a key, edit that file and run `keys-reload`; do not edit a program's copy.

## Keys

Default state (every program):

| Action | Key | Meaning |
| --- | --- | --- |
| `char-left`, `char-right` | `C-h`, `C-l` | One character. In nushell and the viewer, wraps to the line above or below. |
| `line-down`, `line-up` | `C-j`, `C-k` | One line. |
| `word-backward`, `word-forward` | `M-h`, `M-l` | One word. |
| `paragraph-backward`, `paragraph-forward` | `M-k`, `M-j` | One paragraph: to the previous or next blank line. |
| `line-start`, `line-end` | `C-M-h`, `C-M-l` | Start and end of the line (Ctrl+Alt+H, Ctrl+Alt+L). |
| `buffer-start`, `buffer-end` | `C-M-k`, `C-M-j` | Start and end of the text (Ctrl+Alt+K, Ctrl+Alt+J). |
| `clear` | `C-g` | Ends a selection; without one, clears the text. In Emacs it is `keyboard-quit`. |
| `quit` | `C-q` | Quits the current thing (rule 5). |

Completion state (candidate lists):

| Action | Key | Meaning |
| --- | --- | --- |
| `completion-next` | `C-n` | Next candidate. With the list closed, opens it (pi, nushell). |
| `completion-previous` | `C-p` | Previous candidate. With the list closed, moves up through history (pi, nushell). |
| `completion-accept` | `<tab>` | Accepts the selected candidate. With no list open: completes (pi, nushell), or indents (Emacs). |
| `completion-cancel` | `C-g` | Closes the list (pi). In nushell, C-g closes an open menu first (rule 4). |

Shift on a motion key selects: `C-S-h`, `C-S-j`, `C-S-k`, `C-S-l`, `M-H`, `M-J`, `M-K`, `M-L`, `C-M-S-h`, `C-M-S-l`, `C-M-S-k`, `C-M-S-j`. `clear` and `quit` have no Shift form.

Notation: `C-` is Ctrl, `M-` is Alt, `S-` is Shift (on a letter with Ctrl), so `C-M-h` is Ctrl+Alt+H and `M-H` is Alt+Shift+H. `<tab>` is Tab.

Outside the standard: Ctrl+Alt+Y opens the scrollback viewer from any kitty window (`dotfiles/kitty/kitty.conf`).

## Rules

1. No modes. Every buffer and prompt uses the same keys. Vim states are not part of the standard.
2. Shift on a motion key selects, in Emacs, nushell, the pi prompt, and the scrollback viewer. A plain motion keeps the selection, and Shift on an active selection extends it.
3. Text-editing keys keep their meaning everywhere: `C-c` copy, `C-x` cut, `C-v` paste, `C-z` undo, `C-S-z` redo. In nushell and pi, `C-c` and `C-x` act on a selection and end it.
4. In nushell, `C-g` closes an open completion menu first, using Esc, which reports whether it had a menu or a selection to end. Then it ends a selection, and otherwise clears the line. In pi, `C-g` closes an open list; without one it ends a selection or clears the text. In Emacs it is `keyboard-quit` and does not clear text. A selection ended by `C-g` in nushell keeps the cursor where it is.
5. `C-q` quits the current thing. Emacs kills the buffer and asks before losing changes. pi and nushell quit when the line is empty and do nothing when it has text. A minibuffer clears its input when it has text and aborts the prompt when it is empty. The viewer quits. `C-S-q` quits Emacs and asks before losing changes.
6. A shell or terminal keeps its keys. Emacs vterm, term, comint, and eat turn the motion layer off, and terminal emulators pass keys to the shell.
7. Tab accepts a shown candidate, and Ctrl+N and Ctrl+P move through the candidates. With no list shown, Tab indents in Emacs buffers. Alt+Tab is not bound.
8. A program may bind its own keys to actions that are not in `keys.json` (search, leader, mode commands). It may not give a shared chord a different motion.

## How the keys reach each program

| Program | Reads | Generated file | Notes |
| --- | --- | --- | --- |
| Emacs | `dotfiles/emacs/modules/feat/editing/keys.el`, at start | none | `keys-reload` applies the keys to a running daemon. |
| nushell prompt | `dotfiles/motion/keys.json` through `gen-motion-binds.nu` | `dotfiles/nushell/motion-keys.nu` | New shells read it. An open shell runs `source ~/nixos-config/dotfiles/nushell/motion-keys.nu`. |
| pi prompt and transcript | `keys.json` through `gen-shared-actions.nu` | `modal-editor/shared-actions.ts` | pi reads them when it starts, so restart pi. |
| scrollback viewer | `dotfiles/motion/keys.json`, each time it opens | none | No rebuild needed. |
| Every other program (keyd, all keyboards) | `dotfiles/motion/keys.json` through `gen-keyd-config.nu` | `dotfiles/motion/keyd.conf`, `dotfiles/motion/keyd-passthrough.txt` | Read by the NixOS module `modules/nixos/desktop/motion-keyd.nix`, so a `nixos-rebuild` applies it. `motion-focus.nu` (a user service) bypasses the navigation remaps only while Kitty has focus. The Nushell prompt, pi and the scrollback viewer receive their native chords inside Kitty; Emacs and other apps receive the keyd translations. |

After editing `keys.json`, run `keys-reload`. It also regenerates `dotfiles/motion/keyd.conf`, which takes effect after a `nixos-rebuild`. It regenerates the nushell and pi files, applies the keys in Emacs, and says what to restart. Nix sees only git-tracked files, so `git add` a new file before a rebuild.

## Emacs details

- The motion keys live in an emulation keymap (`keys/motion-map`), searched before any mode's map, so they win over a mode's own key on the same chord. They are off in terminal buffers (vterm, term, comint, eat) and in the minibuffer, whose completion maps keep their keys.
- The keys C-M-h, C-M-l, C-M-k, and C-M-j replace Emacs' defaults in every buffer: `mark-defun`, `reposition-window`, `kill-sexp`, and `default-indent-new-line` are no longer on those keys. C-a, C-e, M-<, and M-> keep Emacs' own commands, which do the same job.
- Other global keys: RET makes a line with indentation, C-RET one without, and C-o an electric newline. C-y is unset.
- Copy, cut, paste, undo, and redo (C-c, C-x, C-v, C-z, C-S-z) are global. Winner's C-c undo and redo, undo-tree's C-x keys, and colorful's C-x keys are unset so they do not hide these keys; winner and undo-tree keep their commands under C-SPC w and C-SPC u. Lisp buffers move their C-c commands under C-SPC , (as org and markdown do). Paste replaces an active region (delete-selection-mode).
- Tab: `tab-always-indent` is `t` in `minibuffer.el` and `emacs.el`. With no list open, Tab indents the line or region. Corfu takes Tab for its popup (`corfu-insert`), and opens the popup on its own (`corfu-auto`). C-M-i still runs Emacs' own completion.
- Corfu and Vertico move through their lists with C-n and C-p, because both remap `next-line` and `previous-line`. Corfu's C-g quits the popup (`corfu-quit`). In Vertico, C-g is `keyboard-quit`, which also aborts the prompt.
- In the minibuffer, Tab runs `completion/minibuffer-tab`: it accepts the shown Vertico candidate, and completes the input when none is shown. M-TAB is still `minibuffer-complete` there.
- Mode-local keys, not in `keys.json`: Dired `h` goes to the parent folder, `l` opens the row, and `i` enters wdired. In wdired, `C-SPC C-c` commits and `C-SPC C-k` aborts. Dirvish and the PDF reader have their own feature documents. cns-mode (Chinese words) keeps its own keys in its buffers.

## Completion lists

| Key | Vertico (minibuffer) | Corfu (buffers) | pi | nushell |
| --- | --- | --- | --- | --- |
| C-n | Next candidate | Next candidate | Next candidate; opens the list when closed | Next candidate; opens the menu when closed |
| C-p | Previous candidate | Previous candidate | Previous candidate; Up when closed | Previous candidate; history when closed |
| Tab | Accepts the candidate | Accepts the candidate (`corfu-insert`) | Applies the selection; completes when closed | Accepts the selected candidate without submitting; opens the menu when closed |
| C-g | Aborts the prompt (`keyboard-quit`) | Closes the popup (`corfu-quit`) | Closes the list | Closes the menu if open; otherwise ends a selection or clears the line (rule 4) |
| RET | Submits, or enters a directory | Inserts the candidate | Pi's own | Accepts the selected candidate while a menu is open (no submit); submits otherwise |

## Scrollback viewer

The viewer (kitty overlay, `dotfiles/nushell/scrollback.nu`) follows the default keys above, with the same selection, clear, and paragraph motions as the prompt. Chinese word boundaries come from the Emacs-pinned Jieba helper through the offsets-only `cnws-offsets` protocol; the legacy Emacs `cnws` protocol is unchanged. The viewer converts UTF-8 byte offsets to code-point positions and rejects cuts inside grapheme clusters. Word motion falls back to the existing whitespace motion if the private helper is unavailable. Its own keys: the arrow keys (they stay within the line), Home, End, Page Up, Page Down, Esc (clears a selection), `q` (quits), `C-c` and `y` (copy the selection with wl-copy), and the mouse (a left drag selects, the wheel scrolls).

The pi prompt and `/transcript` share one local Jieba helper. They prefetch the current and neighboring lines, keep only positions and revision identifiers in their caches, and use the existing motion on a miss. A late reply never moves the cursor. These native motions do not depend on the input remapper.

The patched Nushell prompt offers Chinese word motion in Emacs mode. Start a new patched shell with `with-env {NU_HAN_WORD_MOTION: "1"} { nu }` to try it for one session. The usual `Alt+h` and `Alt+l` chords go to the previous word start and next word end, respectively. Shift starts a selection; plain motion extends an existing selection. The dictionary loads on the first eligible Han move, inside the editor, without a helper process. Non-Han stops and fallback use reedline’s normal word boundaries. Vi, word deletion and cut are unchanged. Without the flag, a new prompt uses the original bindings.

## Fresh editor

`dotfiles/fresh/plugins/cnws-motion.ts` implements the word motions, which the generated Fresh keymap binds (`dotfiles/motion/gen-fresh-keymap.nu`). `M-l` visits two stops per word: its last character, then the position just after it. `M-h` goes to the start of the word the caret is in, or to the previous word start when the caret is already at one. Printable ASCII is split in the plugin. Other text uses `word-spans` from `scrollback-word-broker`, which splits by grapheme cluster and, under Fresh’s wrapper, splits Han runs with cnws. The wrapper sets `FRESH_WORD_BROKER` (`pkgs/fresh.nix`). Lines over 4096 bytes that contain non-ASCII text, and any text when the broker is missing, use Fresh’s built-in `move_word_end` or `move_word_left`, which give one stop per word. Each move waits for the editor to apply its cursor, so a burst of keys lands on each stop in turn.

## Gaps

1. tmux copy mode uses vi keys (`mode-keys vi` in `dotfiles/tmux/tmux.conf`) and does not read `keys.json`.
2. The Ctrl+Alt keys need the kitty keyboard protocol. nushell sets `use_kitty_protocol`, and Emacs and pi negotiate it.
3. Fresh word motion has no committed test. It was checked by starting the packaged `fresh` in tmux and comparing the `SetBufferCursor` entries in its log.

In nushell, C-n is no longer history Next: it opens the menu when the menu is closed. The Down arrow still moves forward in history. This is a deliberate change, not a gap.

## Surfaces

| Surface | Status |
| --- | --- |
| Emacs buffers, minibuffer (Vertico), Corfu popup | Follows |
| Emacs terminals (vterm, term, comint, eat) | Exempt: the shell gets the keys |
| Emacs mode keys (Dired, Dirvish, PDF, wdired, cns-mode) | Mode-local |
| nushell prompt | Follows |
| nushell completion menu | Follows |
| pi prompt editor | Follows (see Rules), unless a local `modal-editor.json` overrides keys |
| pi transcript | Follows for motions. Its search keys are its own: `SPC s s`, and `C-n` and `C-p` step through matches |
| scrollback viewer | Follows (see above) |
| Fresh editor | Follows for word motion (see Fresh editor); other keys from `keys.json` |
| tmux copy mode | Gap 1 |
| kitty (`dotfiles/kitty/kitty.conf`) | Launch key Ctrl+Alt+Y; kitty_mod (Ctrl+Alt+Shift) shortcuts; no motion keys |
| foot (`dotfiles/foot/foot.ini`) | Copy and paste on Ctrl+Shift+C and V; no motion keys |
| fuzzel, swaylock | No keys set in their config files |
| pinentry Qt dialog | Qt's own keys |
| niri | Window and column focus; not text input |
| Plannotator review UI | Outside this repository; its own keys |

## Adding an input program

1. Bind the default actions it supports, from `keys.json`, with the same chords and Shift forms.
2. Bind its own keys only for actions that are not in `keys.json`.
3. Add a row to the surfaces table, with one of: Follows, Partial, Gap, Exempt, Mode-local, Not governed.
4. Add a test that fails when its bindings differ from `keys.json`, as the checks below do.

## Checks

- Emacs (`dotfiles/emacs/tests/`, run with `emacs --batch -Q -l tests/run.el` in `dotfiles/emacs`): `config-test/shared-motion-keys-bind-their-commands`, `config-test/completion-keys-match-the-shared-file`, `config-test/completion-next-and-previous-are-c-n-and-c-p`, `config-test/minibuffer-tab-accepts-a-shown-candidate-and-completes-otherwise`, and `config-test/corfu-tab-accepts-and-ctrl-keys-keep-corfu-bindings`.
- pi (`bun test dotfiles/pi/agent/extensions/modal-editor/test dotfiles/pi/agent/extensions/transcript/test`): key parsing, keymap validation, selection, and the shared synthetic Jieba fixture with fallback, cache invalidation, failure, and process-reaping checks. With `TEST_CNWS_OFFSETS` set to the packaged `cnws-offsets` path, the same fixture checks byte offsets and forward/backward cursor destinations against the real dictionary.
- nushell and viewer: `nu tests/scrollback/run.nu` (key notation, the table built from `keys.json`, paragraph and line motions, and key events); `nu tests/scrollback/check-word-segmentation.nu` with the packaged broker on `PATH` exercises the same fixtures in the real viewer handler, including stdin, selection, grapheme stops, fallback, helper reuse, and cleanup.
- Patched reedline: the unit tests added by `pkgs/nushell/reedline-han-word.patch` and `pkgs/nushell/reedline-han-word.rs` cover both word directions, selection reversal, stock non-Han and Vi movement, and byte offsets from the shared Jieba fixtures.
- Generators: `nu dotfiles/motion/gen-motion-binds.nu` and `nu dotfiles/pi/agent/extensions/modal-editor/gen-shared-actions.nu`. Run them again and check that the files do not change.
