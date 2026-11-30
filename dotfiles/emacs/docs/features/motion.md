# Motion rules

Which keys move the cursor in each Evil state.  Checked in the running Emacs
daemon by looking up each key's binding in a buffer in that state.  The policy is
in `modules/feat/editing/evil.el`; the Evil layout is in [Evil editing](evil.md).

## Which state a buffer starts in

| State | Buffers | Keys |
| --- | --- | --- |
| Normal (default) | Text, code, and most other buffers | Vim motions and operators |
| Visual | Entered from Normal with `v`, `V`, or `C-q` | Vim motions; operators act on the selection |
| Motion | Evil's default list: `Man-mode`, `woman-mode`, `apropos-mode`, `dictionary-mode`, `ert-results-mode`, `speedbar-mode`, `undo-tree-visualizer-mode`, `color-theme-mode`, `command-history-mode` | Vim motions only; no operators such as `d`, `c`, or `y` |
| Insert | After `i`, `a`, `o`, and similar | Ctrl letters for the cursor, `M-h`/`M-l` for words |
| Emacs | `vterm-mode` and `eat-mode` (set here), plus the current `evil-emacs-state-modes`, which includes `magit-status-mode`, `magit-log-mode`, `magit-diff-mode`, `org-agenda-mode`, `pdf-view-mode`, `doc-view-mode`, and `ediff-mode` | Emacs keys, unchanged |

The minibuffer keeps Emacs keys (Vertico, Consult).

## Rules

1. Normal, Visual, and Motion use Vim motions.  Meta letters are undefined there.
   Known exception: `M-{` and `M-}` (see Known gaps).
2. Ctrl-arrows, `<home>`/`<end>`, and `<prior>`/`<next>` work in every state.
3. Insert uses `C-h`/`C-j`/`C-k`/`C-l` for the cursor and `M-h`/`M-l` for words.
   Its Ctrl letters follow Vim, not Emacs.
4. Emacs state keeps the Emacs keys.  `M-h` is `mark-paragraph` there, and `M-x`
   is unbound (use `SPC SPC` in Normal).
5. Ctrl-clipboard and undo keys work everywhere: `C-c` copy, `C-x` cut, `C-v`
   paste, `C-z` undo, `C-S-z` redo.

## Motion keys per state

| Action | Normal and Visual | Motion | Insert | Emacs state |
| --- | --- | --- | --- | --- |
| Left / right | `h` / `l`, `C-h`, `<left>` / `<right>` | same, `C-l` undefined | `C-h` / `C-l`, `<left>` / `<right>` (left-char, right-char) | `C-b` / `C-f`, `<left>` / `<right>` |
| Down / up | `j` / `k`, `C-j` (down only) | same as Normal | `C-j` / `C-k` | `C-n` / `C-p` |
| Visual line down / up | `gj` / `gk` | same | none | none |
| Word forward / back | `w` / `b` | same | `M-l` / `M-h` | `M-f` / `M-b` |
| Word end, back to end | `e` / `ge` | same | none | none |
| WORD forward / back / end | `W` / `B` / `E`, `gE` | same | none | none |
| Word, Ctrl-arrows | `C-<right>` / `C-<left>` (right-word, left-word) | same | same | same |
| Line start / end | `0`, `^`, `$`, `g_`, `<home>` / `<end>` | same | `<home>` / `<end>` | `C-a` / `C-e`, `<home>` / `<end>` |
| Paragraph | `{` / `}`, `C-<up>` / `C-<down>`, `M-{` / `M-}` (see Known gaps) | same | `C-<up>` / `C-<down>`, `M-{` / `M-}` | `C-<up>` / `C-<down>`, `M-{` / `M-}` |
| Sentence | `(` / `)` | same | none | `M-a` / `M-e` |
| File start / end | `gg` / `G` | same | none | `M-<` / `M->` |
| Screen top / middle / bottom | `H` / `M` / `L` | same | none | none |
| Matching bracket | `%` | same | none | none |
| Half page | `C-d` / `C-u` | same | `C-d` shifts the line left, `C-u` deletes to indentation | `C-d` deletes a character, `C-u` is a prefix argument |
| Page | `C-f` / `C-b` | same | undefined | `C-f` / `C-b` move by character |
| Page scroll, any state | `<prior>` / `<next>` (pixel scroll) | same | same | same |
| Line scroll | `C-e` / `C-y` | same | `C-e` / `C-y` copy from below / above | `C-e` end of line, `C-y` yank |
| Jump back / forward | `C-o` / `C-i` | same | `C-o` runs one Normal command, `C-i` is Tab | `C-o` opens a line, `C-i` is Tab |
| Definition / back | `M-.` / `M-,` | same | same | same |
| Next / previous match, else line | `C-n` / `C-p` (matches while cursors or a PDF search are active) | same | same | `C-n` / `C-p` next-line, previous-line |

Visual uses the Normal column for every motion.  Motion uses the same motions
without operators.

## Removed keys

- Meta letters, `M-<`, `M->`, `M-;`, `M-/`, `M-SPC`, `M-'`, `M-#`: undefined in
  Normal, Visual, and Motion.  `M-x` is removed everywhere.
- `C-a`, `C-k`, `C-l`, `C-t`: undefined in Normal, Visual, and Motion.
- `C-r` and `C-s`: undefined in Motion; `C-s` is undefined in Normal and Visual too
  (search starts from `SPC s s`).
- `C-b`, `C-f`, `C-s`: undefined in Insert.
- `C-h` moves left in Normal and Insert; help is `<f1>` and `SPC h`.

## Mode-local motion

- **PDF:** `w`/`b` by word, `j`/`k` by line, `C-o`/`C-i` back and forward in page
  history.  `C-o` there is history, not the jump list.
- **Dirvish:** `j`/`k` by row, `C-o`/`C-i` back and forward in directory history.
- **Chinese text (`cns-mode`):** `M-f`/`M-b` move by Chinese word in Emacs state.
  Normal and Visual have no Meta keys, so Chinese word motion is unavailable there.

## Known gaps

- `M-{` and `M-}` still run Emacs paragraph motion in Normal, Visual, Motion, and
  Insert.  The policy does not undefine them, and the audit test does not list them,
  so the audit passes with them present.
- `C-u` scrolls in Normal and deletes to indentation in Insert.
- `C-o` and `C-i` move in the jump list in Normal, but move through history in PDF
  and Dirvish.
- The Emacs-state modes above keep their own keys, including the magit and
  org-agenda views.  Whether they should follow Vim is open (Inbox thread `evil-keys`).
