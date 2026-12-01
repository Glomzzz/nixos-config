# Motion rules

Cursor motion and scrolling in the programs under nixos-config that bind it. The keys
are shared through `dotfiles/motion/keys.json`: each motion is an action with its keys
per state, and each program maps the action to its own command.

The Emacs cells were checked against the running daemon, by looking up each key in a
buffer in that state. The pi editor and fish cells come from their config and tests.

## Shared key file

`dotfiles/motion/keys.json` lists each action with its keys for `normal`, `visual`,
`motion`, `insert`, and `completion`. Programs read it as follows:

| Program | How it reads the file | Code |
| --- | --- | --- |
| Emacs (Evil) | `evil/apply-motion-keys` binds each Vim-state key to its command | `modules/feat/editing/evil.el` |
| fish | `motion-keys.nix` generates `bind` lines for the motions it knows | `modules/home/shell/motion-keys.nix` |
| pi prompt | `shared-actions.ts` is generated from the file by `gen-shared-actions.ts`; run it after each edit to `keys.json`. `defaults.ts` adds the editor's own actions from `own-actions.ts` | `dotfiles/pi/agent/extensions/modal-editor/gen-shared-actions.ts` |

Drift tests fail when a key differs from the file: `config-test/motion-keys-match-the-shared-file`
(`tests/evil-tests.el`), `config-test/completion-keys-match-the-shared-file`
(`tests/minibuffer-tests.el`), and `test/defaults.test.ts` in the modal editor. Nix only
sees git-tracked files, so `git add` the file before a rebuild.

## Which state a buffer starts in

| State | Buffers | Keys |
| --- | --- | --- |
| Normal (default) | Text, code, and most other buffers, including the modes in the next section | Vim motions and operators |
| Visual | Entered from Normal with `v`, `V`, or `C-S-v` | Vim motions; operators act on the selection |
| Motion | Evil's default list: `Man-mode`, `woman-mode`, `apropos-mode`, `dictionary-mode`, `ert-results-mode`, `speedbar-mode`, `undo-tree-visualizer-mode`, `color-theme-mode`, `command-history-mode` | Vim motions only; no operators |
| Insert | After `i`, `a`, `o`, and similar | Ctrl letters for the cursor, `M-h`/`M-l` for words, `M-j`/`M-k` for paragraphs |
| Emacs | `vterm-mode` and `eat-mode` (set here) | The Vim motion keys `C-h`/`C-j`/`C-k`/`C-l` and `M-h`/`M-l`/`M-j`/`M-k`; vterm keeps its shell keys |

The minibuffer keeps Emacs keys, except the completion keys below.

Every other mode in Evil's Emacs-state list starts in Normal, including `magit-status-mode`,
`magit-log-mode`, `magit-diff-mode`, `org-agenda-mode`, `pdf-view-mode`, `doc-view-mode`,
and `ediff-mode`. Installed modes that evil-collection does not cover keep their own keys in
Normal (through `evil-make-overriding-map`): `5x5-mode`, `blackbox-mode`,
`bookmark-edit-annotation-mode`, `bubbles-mode`, `completion-list-mode`, `dun-mode`,
`ediff-meta-mode`, the six `gdb-*-mode` buffers, `gomoku-mode`, `mh-folder-mode`,
`mpuz-mode`, and `solitaire-mode`.

## Rules

1. Normal, Visual, and Motion use Vim motions. Meta letters are undefined there, except `M-h`/`M-l` (words) and `M-j`/`M-k` (paragraphs).
2. `M-{` and `M-}` are Tempel snippet field keys. Inside a snippet they move between
   fields in every Vim state. Outside one they are undefined. `M-.` and `M-,` stay in
   Normal state, because typst and eglot use them for definition jumps.
3. `M-j` and `M-k` move by paragraph in Normal, Visual, Motion, and Insert.
4. Ctrl-arrows, `<home>`/`<end>`, and `<prior>`/`<next>` work in every state.
5. Insert uses `C-h`/`C-j`/`C-k`/`C-l` for the cursor and `M-h`/`M-l` for words, and `M-<backspace>` deletes the word before the cursor. Its
   Ctrl letters follow Vim, not Emacs.
6. Emacs state binds the Vim motion keys in place of its Emacs keys (Q2, evil-keys). vterm keeps its shell keys, and `C-h` stays help there. `M-x` is unbound
   (use `SPC SPC` in Normal).
7. Clipboard and undo keys work everywhere: `C-c` copy, `C-x` cut, `C-v` paste, `C-z`
   undo, `C-S-z` redo.

## Motion keys per state (Emacs)

`same` means the same keys as the Normal column.

| Action | Normal and Visual | Motion | Insert | Emacs state |
| --- | --- | --- | --- | --- |
| Left / right | `h` / `l`, `C-h` / `C-l`, `<left>` / `<right>` | same | `C-h` / `C-l`, `<left>` / `<right>` | `C-h` / `C-l`, `<left>` / `<right>` |
| Down / up | `j` / `k`, `C-j` / `C-k` | same | `C-j` / `C-k` | `C-j` / `C-k`, `C-n` / `C-p`, next and previous line |
| Visual line down / up | `gj` / `gk` | same | none | none |
| Word forward / back | `w` / `b`, `M-l` / `M-h` | same | `M-l` / `M-h` | `M-l` / `M-h` |
| Delete word back | none | none | `M-<backspace>` | Emacs default (`M-DEL`) |
| Word end, back to end | `e` / `ge` | same | none | none |
| WORD forward / back / end | `W` / `B` / `E`, `gE` | same | none | none |
| Word, Ctrl-arrows | `C-<right>` / `C-<left>` | same | same | same |
| Line start / end | `0`, `^`, `$`, `g_`, `<home>` / `<end>`, `C-S-h` / `C-S-l` | same | `<home>` / `<end>`, `C-S-h` / `C-S-l` | `C-a` / `C-e`, `<home>` / `<end>` |
| Paragraph | `{` / `}`, `M-j` / `M-k`, `C-<up>` / `C-<down>`; `M-{` / `M-}` in snippets only | same | `M-j` / `M-k`, `C-<up>` / `C-<down>`; `M-{` / `M-}` in snippets only | `M-j` / `M-k`, `C-<up>` / `C-<down>`, `M-{` / `M-}` |
| Sentence | `(` / `)` | same | none | Emacs default |
| Clear and quit (`clear`, `quit`) | `C-q`: Emacs kills the buffer (`quit`); fish clears the line (`clear`); pi clears the prompt if it has text, else quits pi | same | `C-q`: pi clears or quits; fish clears the line; Emacs keeps quoted-insert in Insert | none; the minibuffer clears or aborts on C-q |
| File start / end | `gg` / `G` | same | none | `M-<` / `M->` |
| Screen top / middle / bottom | `H` / `M` / `L` | same | none | none |
| Matching bracket | `%` | same | none | none |
| Half page | `C-d` / `C-u` | same | `C-d` shifts the line left, `C-u` deletes to indentation | `C-d` deletes forward, `C-u` is a prefix argument |
| Page | `C-f` / `C-b` | same | undefined | `C-f` / `C-b`, forward and backward character |
| Page scroll, any state | `<prior>` / `<next>` (pixel scroll) | same | same | same |
| Line scroll | `C-e` / `C-y` | same | `C-e` / `C-y` copy from below and above | `C-e` end of line, `C-y` yank |
| Jump back / forward | `C-o` / `C-i` | same | `C-o` runs one Normal command, `C-i` is Tab | `C-o` opens a line, `C-i` is Tab |
| Definition / back | `M-.` / `M-,` | same | same | same |
| Next / previous match, else line | `C-n` / `C-p` (matches while cursors or a PDF search are active) | same | same | `C-n` / `C-p`, next and previous line |

Visual uses the Normal column for every motion. `l` and `C-l` stop on the last character; `$` goes to the end of the line, so a selection can include the line break. Motion uses the same motions without
operators.

## Completion lists

| Key | Vertico (minibuffer) | Corfu (in-buffer popup) |
| --- | --- | --- |
| `C-n` / `C-p` | Next and previous candidate | Next and previous candidate |
| `C-d` / `C-u` | Half a page down and up while candidates are shown; otherwise delete forward and universal argument | Half a page down and up |
| `C-j` / `C-k` | No selection. `C-j` still submits the prompt | No selection; `C-j` and `C-k` are unbound |

Corfu's keys are active only while its popup is shown.

## Removed keys

- Meta letters except `M-h`, `M-j`, `M-k`, and `M-l`; also `M-<`, `M->`, `M-;`, `M-/`, `M-SPC`, `M-'`, `M-#`: undefined in Normal,
  Visual, and Motion. `M-x` is removed everywhere.
- `M-{` and `M-}`: undefined outside snippets in Normal, Visual, Motion, and Insert.
- `C-a`, `C-t` in Normal, Visual, and Motion; `C-r` and `C-s` in all three.
- `C-b`, `C-f`, and `C-s` in Insert.
- `C-h` moves left in Normal and Insert. Help is `<f1>` and `SPC h`.

## Mode-local motion

- **PDF:** `w`/`b` by word, `j`/`k` by line, `C-o`/`C-i` back and forward in page history.
  `C-o` there is history, not the jump list.
- **Dirvish:** `j`/`k` by row, `C-o`/`C-i` back and forward in directory history.
- **Dired (plain and Dirvish):** `h` goes to the parent folder and `l` opens the folder or file on the row, in Normal state. Vim `h` and `l` still move by character in text buffers. `SPC f u` in a file opens its folder with the file selected (`dired-jump`).
- **Chinese text (`cns-mode`):** `M-f`/`M-b` move by Chinese word in Emacs state. Normal
  and Visual undefine Meta keys, so Chinese word motion is unavailable there.

## Known gaps

- `C-u` scrolls in Normal and deletes to indentation in Insert.
- `C-o` and `C-i` move in the jump list in Normal, but through history in PDF and Dirvish.
- The minibuffer's `C-d` and `C-u` page the candidate list only while it is shown.
- In Visual, `$` goes to the end of the line, so the selection can include the line break and `d` or `c` can join lines. Vim's `v$` does the same.
- Chinese word keys (`M-f`/`M-b`) do not run in Normal or Visual.

## Other programs

| Program | Config | Motion keys | Status |
| --- | --- | --- | --- |
| Emacs (Evil) | `modules/feat/editing/evil.el` | As above | Follows the standard |
| pi prompt | `dotfiles/pi/agent/extensions/modal-editor/` | Insert and Normal modes; motions and operators from `defaults.ts` | Follows the standard, with two Insert differences: `C-j` moves down instead of inserting a newline (use shift+enter), and `C-k` moves up instead of deleting to line end. Both can be changed in `modal-editor.json`. See its README. |
| pi transcript | `dotfiles/pi/agent/extensions/transcript/` | The Vim motions with a column cursor (`h l 0 ^ $ w b e W B E { } gg G H M L`), `C-d`/`C-u`, `C-f`/`C-b`, `C-e`/`C-y`, `C-n`/`C-p`; keys from the shared file. `SPC s s` searches. Messages render as Markdown. Follows the standard. |
| fish | `dotfiles/fish/config.fish`, `modules/home/shell/motion-keys.nix` | Vi mode. `h j k l`, `C-h C-l C-j C-k` in Insert, `w b W B`, `0 $`, `C-S-h`/`C-S-l`, `C-left`/`C-right`, `M-h`/`M-l`, `M-<backspace>` | Gaps: `^`, `e`, `gg`, `G`, and scroll and page keys are not bound. Insert `C-j`, `C-h`, and `C-k` replace fish's defaults (`execute`, `backward-delete-char`, `kill-line`): `C-j` no longer runs a command, `C-h` moves left instead of deleting, and `C-k` no longer kills to line end. Enter still runs a command. Open question. Fish's vi mode drops its default `alt-backspace`, so the file binds it. |
| tmux copy mode | `modules/home/programs/cli/programs.nix` (`keyMode = "vi"`) | `h j k l`, `w b e`, `W B E`, `0 ^ $`, `{ }`, `%`, `g G`, `H M L`, `C-d C-u C-f C-b C-e C-y` | `C-n` and `C-p` move the cursor down and up; `n` and `N` step matches. Follows the standard. |
| niri | `modules/home/desktop/niri/settings.nix` | Column focus `Mod+H`/`Mod+L` and `Mod+Left`/`Mod+Right`; window focus `Mod+J`/`Mod+K` and `Mod+Up`/`Mod+Down`; workspace focus `Mod+Ctrl+J`/`Mod+Ctrl+K`; monitor focus `Mod+Ctrl+H`/`Mod+Ctrl+L`. | Focus keys, not text motion. Kept as is (decided in the evil-keys thread): `Mod+J`/`Mod+K` focus windows, not workspaces. |
| kitty | `modules/home/shell/kitty.nix` | None (copy, paste, and scrollback) | No motion keys. No change. |
| foot | `modules/home/shell/foot.nix` | None (search and font) | No motion keys. No change. |
| less (pager) | `programs.cli` | Vim keys | No change. |
| JetBrains | `modules/home/programs/dev/editor/jetbrains.nix` | No IdeaVim config | None. |
