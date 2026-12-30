# Motion keys

How each program in nixos-config gets the keys of the motion-key standard, and how to check them. The key table is `dotfiles/motion/keys.json`. To change a key, edit that file and run `keys-reload`; do not edit a program's copy.

## Keys

The standard itself, with every key and its meaning, is ryzome's `docs/keymap/standard.md`; the reasons are ryzome's `docs/decisions/` (0001 onward). This file does not repeat the table. In short: Alt chords move and edit inside text, Ctrl chords are the keys shared across programs (clipboard, search, tabs, region keys, `C-g` clear, `C-q` close; in Emacs the region keys walk files instead, decision 0032), Shift on a motion moves by the next larger unit, and `M-SPC` turns on the selection layer.

`keys.json` names each action and its chord. Emacs, nushell, pi, the scrollback viewer, and keyd read it. What keyd sends in programs without their own config is in `dotfiles/motion/keyd.json` (every program) and `dotfiles/motion/keyd-apps.json` (one table per program).

Notation: `C-` is Ctrl, `M-` is Alt, `S-` is Shift (on a letter with Ctrl), so `C-M-h` is Ctrl+Alt+H and `M-H` is Alt+Shift+H. `<tab>` is Tab.

## Rules

1. No modes. Every buffer and prompt uses the same keys. Vim states are not part of the standard. The selection layer (`M-SPC`) and the navigation layer (`C-h` in programs without their own region keys) are short layers that Escape or a window switch ends (ryzome decisions 0020, 0024).
2. Shift on a motion key moves by the next larger unit (character to word, line to paragraph, page to document); it does not select (ryzome decisions 0011, 0018). Selection comes from the selection layer, `M-SPC`: motion keys in it extend the selection, and Escape leaves the layer and keeps the selection (decision 0020).
3. Text-editing keys keep their meaning everywhere: `C-c` copy, `C-x` cut, `C-v` paste, `C-z` undo, `C-S-z` redo. In nushell and pi, `C-c` and `C-x` act on a selection and end it.
4. In nushell, `C-g` closes an open completion menu first, using Esc, which reports whether it had a menu or a selection to end. Then it ends a selection, and otherwise clears the line. In pi, `C-g` closes an open list; without one it ends a selection or clears the text. In Emacs it is `keyboard-quit` and does not clear text. A selection ended by `C-g` in nushell keeps the cursor where it is.
5. `C-q` closes the current thing, and `C-S-q` reopens the last closed tab or buffer (ryzome decision 0027). Emacs kills the buffer and asks before losing changes. pi and nushell quit when the line is empty and do nothing when it has text. A minibuffer clears its input when it has text and aborts the prompt when it is empty. The viewer quits. In Emacs, `C-S-q` reopens the file of the last killed buffer.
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
| Every other program (keyd, all keyboards) | `dotfiles/motion/keys.json`, `keyd.json` and `keyd-apps.json` through `gen-keyd-config.nu` | `dotfiles/motion/keyd.conf`, `dotfiles/motion/keyd-binds.json` | Read by the NixOS module `modules/nixos/desktop/motion-keyd.nix`, so a `nixos-rebuild` applies it. `motion-focus.nu` (a user service) applies the table of the focused program: it turns every translation off in kitty and Emacs, which bind the standard themselves, gives Firefox, Telegram, Thunar, WeChat and QQ their own keys (`keyd-apps.json`; QQ's `C-l` and `C-j` reach `region-click` through niri binds), and leaves the selection and navigation layers on a window switch. Waybar was replaced by Quickshell, which shows SEL or NAV while one of those layers is on (`shell-keyd-layer`). |

After editing `keys.json`, run `keys-reload`. It also regenerates `dotfiles/motion/keyd.conf`, which takes effect after a `nixos-rebuild`. It regenerates the nushell and pi files, applies the keys in Emacs, and says what to restart. Nix sees only git-tracked files, so `git add` a new file before a rebuild.

## Emacs details

- The motion keys live in an emulation keymap (`keys/motion-map`), searched before any mode's map, so they win over a mode's own key on the same chord. They are off in terminal buffers (vterm, term, comint, eat) and in the minibuffer, whose completion maps keep their keys.
- Most motion keys are Alt chords, so they replace Emacs' own commands on those chords in every buffer (for example `M-h` `mark-paragraph`, `M-l` `downcase-word`, `M-d` `kill-word`, `M-f` `forward-word`). `C-a` is select-all (`mark-whole-buffer`). Help moved from `C-h` to F1.
- File keys (ryzome decision 0032): `C-h` shows the file's folder in the same window with point on the file (in a folder view, the parent folder); `C-j` and `C-k` open the next and previous file of the same folder, in the folder view's order, hidden files included, folders skipped, wrapping at the ends, and the file left behind stays open (in a folder view they move one row); `C-l` enters the folder or opens the file on the row in a folder view and does nothing in a file. These replace Emacs' `C-h` help, `C-j` newline, `C-k` kill-line, and `C-l` recenter.
- Pane keys: `C-M-h`, `C-M-j`, `C-M-k`, `C-M-l` select the pane to the left, below, above, and right (`windmove`) and stop at the frame's edge; vterm keeps them, so a terminal pane can be left by direction. They replace `mark-defun`, `default-indent-new-line`, `kill-sexp`, and `reposition-window`. `M-s`/`M-S` still cycle panes in order. Other C-M- chords keep Emacs' defaults unless they duplicate an action in keys.json (see the dropped keys below).
- Other global keys: RET makes a line with indentation, C-RET one without, and C-o an electric newline. C-y is unset.
- Emacs' own keys for actions the standard already has are unset: C-b, C-d, C-e, C-s, C-w, M-w, M-v, M-<, M->, M-m, M-%, M-!, M-x, M-X, M-,, C-M-n, C-M-p, C-M-u, and C-M-%. Each action stays on its keys.json chord (for example C-f search, C-x cut, C-c copy, M-I/M-U buffer ends, M-0/M-9 list groups, M-[ location back).
- Copy, cut, paste, undo, and redo (C-c, C-x, C-v, C-z, C-S-z) are global. C-x also lives in the emulation keymap so mode prefixes such as Org and Markdown's C-x n or diff-hl's C-x v cannot hide cut. Winner's C-c undo and redo, undo-tree's C-x keys, and colorful's C-x keys are unset so they do not hide these keys; winner and undo-tree keep their commands under C-SPC w and C-SPC u. Lisp buffers move their C-c commands under C-SPC , (as org and markdown do). Paste replaces an active region (delete-selection-mode).
- Tab: `tab-always-indent` is `t` in `minibuffer.el` and `emacs.el`. With no list open, Tab indents the line or region. Corfu takes Tab for its popup (`corfu-insert`), and opens the popup on its own (`corfu-auto`). C-M-i still runs Emacs' own completion.
- Corfu and Vertico move through their lists with C-n and C-p, because both remap `next-line` and `previous-line`. Corfu's C-g quits the popup (`corfu-quit`). In Vertico, C-g is `keyboard-quit`, which also aborts the prompt.
- In the minibuffer, Tab runs `completion/minibuffer-tab`: it accepts the shown Vertico candidate, and completes the input when none is shown. M-TAB is still `minibuffer-complete` there.
- Mode-local keys, not in `keys.json`: Dired `h` goes to the parent folder, `l` opens the row, and `i` enters wdired; in a folder view `M-h` and `M-l` move by character like everywhere else. In wdired, `C-SPC C-c` commits and `C-SPC C-k` aborts. Dirvish and the PDF reader have their own feature documents. cns-mode (Chinese words) keeps its own keys in its buffers.

## Completion lists

| Key | Vertico (minibuffer) | Corfu (buffers) | pi | nushell |
| --- | --- | --- | --- | --- |
| C-n | Next candidate | Next candidate | Next candidate; opens the list when closed | Next candidate; opens the menu when closed |
| C-p | Previous candidate | Previous candidate | Previous candidate; Up when closed | Previous candidate; history when closed |
| Tab | Accepts the candidate | Accepts the candidate (`corfu-insert`) | Applies the selection; completes when closed | Accepts the selected candidate without submitting; opens the menu when closed |
| C-g | Aborts the prompt (`keyboard-quit`) | Closes the popup (`corfu-quit`) | Closes the list | Closes the menu if open; otherwise ends a selection or clears the line (rule 4) |
| RET | Submits, or enters a directory | Inserts the candidate | Pi's own | Accepts the selected candidate while a menu is open (no submit); submits otherwise |

## Scrollback viewer

The viewer (kitty overlay, `dotfiles/nushell/scrollback.nu`, opened with `C-l` at the nushell prompt) follows `keys.json`, with the same selection, clear, and paragraph motions as the prompt. Chinese word boundaries come from the Emacs-pinned Jieba helper through the offsets-only `cnws-offsets` protocol; the legacy Emacs `cnws` protocol is unchanged. The viewer converts UTF-8 byte offsets to code-point positions and rejects cuts inside grapheme clusters. Word motion falls back to the existing whitespace motion if the private helper is unavailable. Its own keys: the arrow keys (they stay within the line), Home, End, Page Up, Page Down, Esc (clears a selection), `q` (quits), `C-c` and `y` (copy the selection with wl-copy), and the mouse (a left drag selects, the wheel scrolls).

The pi prompt and `/transcript` share one local Jieba helper. They prefetch the current and neighboring lines, keep only positions and revision identifiers in their caches, and use the existing motion on a miss. A late reply never moves the cursor. These native motions do not depend on the input remapper.

The patched Nushell prompt offers Chinese word motion in Emacs mode. Start a new patched shell with `with-env {NU_HAN_WORD_MOTION: "1"} { nu }` to try it for one session. The word chords, `M-y` and `M-o`, go to the previous word start and next word end, respectively; in the selection layer they extend the selection. The dictionary loads on the first eligible Han move, inside the editor, without a helper process. Non-Han stops and fallback use reedline’s normal word boundaries. Vi, word deletion and cut are unchanged. Without the flag, a new prompt uses the original bindings.

## Gaps

1. tmux copy mode uses vi keys (`mode-keys vi` in `dotfiles/tmux/tmux.conf`) and does not read `keys.json`.
2. The Ctrl+Alt keys need the kitty keyboard protocol. nushell sets `use_kitty_protocol`, and Emacs and pi negotiate it.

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
| tmux copy mode | Gap 1 |
| Zellij (`dotfiles/zellij/config.kdl`) | Partial: direct pane and tab navigation; `Ctrl+B` for destructive actions and as a fallback. See below. |
| kitty (`dotfiles/kitty/kitty.conf`) | `C-l` at the nushell prompt opens the scrollback viewer; kitty_mod (Ctrl+Alt+Shift) shortcuts; keyd passes keys through, and the shell or program binds them |
| foot (`dotfiles/foot/foot.ini`) | Copy and paste on Ctrl+Shift+C and V; no motion keys |
| fuzzel, quickshell-lock | No motion keys set in their config files |
| pinentry Qt dialog | Qt's own keys |
| niri | Window and column focus; not text input |
| Plannotator review UI | Outside this repository; its own keys |

### Zellij

Hold Ctrl+Alt and tap `h/j/k/l` to focus adjacent panes without crossing tab boundaries. `M-s` / `M-S` cycle panes, `M-4` splits below and `M-$` splits right. `M-3` zooms or restores the current pane without closing others. `C-<tab>` / `C-S-<tab>` cycle tabs and `C-1` through `C-9` jump to the numbered tab. Use `C-M-t` for a new tab: `C-t` stays available to Pi's session tree.

Close a pane with `C-b 2`, not `M-2`. `C-b W` closes the tab, `C-b d` detaches and `C-b q` quits. The original prefix commands still work, including `C-b C-b` to send a literal Ctrl+B. Direct shortcuts take priority over the same keys in a nested terminal editor or multiplexer. Use the prefix alternatives on terminals that cannot distinguish modified keys.

## Adding an input program

1. Bind the default actions it supports, from `keys.json`, with the same chords and Shift forms.
2. Bind its own keys only for actions that are not in `keys.json`.
3. Add a row to the surfaces table, with one of: Follows, Partial, Gap, Exempt, Mode-local, Not governed.
4. Add a test that fails when its bindings differ from `keys.json`, as the checks below do.

## Checks

- Emacs (`dotfiles/emacs/tests/`, run with `emacs --batch -Q -l tests/run.el` in `dotfiles/emacs`): `config-test/shared-motion-keys-bind-their-commands`, `config-test/completion-keys-match-the-shared-file`, `config-test/completion-next-and-previous-are-c-n-and-c-p`, `config-test/minibuffer-tab-accepts-a-shown-candidate-and-completes-otherwise`, and `config-test/corfu-tab-accepts-and-ctrl-keys-keep-corfu-bindings`.
- pi (`bun test dotfiles/pi/agent/extensions/modal-editor/test dotfiles/pi/agent/extensions/transcript/test`): key parsing, keymap validation, selection, and the shared synthetic Jieba fixture with fallback, cache invalidation, failure, and process-reaping checks. With `TEST_CNWS_OFFSETS` set to the packaged `cnws-offsets` path, the same fixture checks byte offsets and forward/backward cursor destinations against the real dictionary.
- nushell and viewer: `nu tests/scrollback/run.nu` (key notation, the table built from `keys.json`, paragraph and line motions, and key events); `nu tests/scrollback/check-word-segmentation.nu` with the packaged broker on `PATH` exercises the same fixtures in the real viewer handler, including stdin, selection, grapheme stops, fallback, helper reuse, and cleanup.
- Patched reedline: the unit tests added by `overlays/nushell/reedline-han-word.patch` and `overlays/nushell/reedline-han-word.rs` cover both word directions, selection reversal, stock non-Han and Vi movement, and byte offsets from the shared Jieba fixtures.
- Firefox: `node tests/firefox-motion-keys/paragraphs.test.mjs` (blank-line paragraph motion, ryzome decision 0030) and `nu tests/firefox-motion-keys/run.nu` (a headless Firefox drives the tab picker, the command list, the input hints and paragraph motion in a throwaway profile).
- motion-focus: `nu tests/motion-focus/run.nu` runs the watcher against a fake keyd and niri: a bind that fails while keyd is down is retried, a keyd restart gets the table again, and a focus change gets the new program's table.
- Zellij: `nu --no-config-file tests/zellij/run.nu` checks the direct keymap against `keys.json`, including the deliberate exceptions and the keys reserved for applications.
- Generators: `nu dotfiles/motion/gen-motion-binds.nu` and `nu dotfiles/pi/agent/extensions/modal-editor/gen-shared-actions.nu`. Run them again and check that the files do not change.
