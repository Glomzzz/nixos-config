# Evil editing

Evil gives the Emacs config Vim-style modal editing. Text starts in Normal state;
terminal buffers (`vterm`) start in Emacs state so their own keys work. The
minibuffer keeps Emacs keys (Vertico, Consult, `C-r` history).

Which keys move the cursor in each state: [Motion rules](motion.md).

Files: `modules/feat/editing/evil.el` (packages, options, global keys),
`leader.el` (the `SPC` groups), `multi-cursor.el` (evil-mc), and the mode-local
keys in each feature file.

## Keys that work in every state

| Key | Action |
| --- | --- |
| `C-c` | Copy (`kill-ring-save`); never interrupts |
| `C-x` | Cut (`kill-region`) |
| `C-v` | Paste (`yank`) |
| `C-z` | Undo text edits (undo-tree) |
| `C-S-z` | Redo |

`C-c`, `C-x`, and `C-v` replace the former `C-c`/`C-x` prefixes. Modes that keep
their own `C-c` prefix have it moved under `SPC ,` (see below). Normal-state `u`
and `C-r` no longer undo; use `C-z` and `C-S-z`. Vim's visual block is `C-S-v` (GUI frames). `C-q` closes the current buffer in Normal, Visual, and Motion.

## Scrolling (Normal, Visual, and Motion)

| Key | Action |
| --- | --- |
| `C-d` / `C-u` | Half page down / up |
| `C-f` / `C-b` | Page down / up |
| `C-e` / `C-y` | One line down / up |
| `j`, `k`, `gg`, `G` | Unchanged Vim motions |

## Meta keys

In Normal, Visual, and Motion the Meta keys are `M-h`/`M-l` (words) and `M-j`/`M-k` (paragraphs); the others are undefined.  `SPC SPC` is removed everywhere; run
commands with `SPC SPC` (`execute-extended-command`).  `M-.` and `M-,` stay in
Normal state because typst and eglot use them for definition jumps.  Emacs
state keeps the Vim motion keys (`C-h`, `C-j`, `C-k`, `C-l`, `M-h`, `M-l`, `M-j`, `M-k`); vterm keeps its shell keys, and `SPC SPC` is gone there too.

## Insert state

| Key | Action |
| --- | --- |
| `C-h` / `C-j` / `C-k` / `C-l` | Left / down / up / right |
| `M-h` / `M-l` | Previous / next word |
| `C-u` | Delete back to indentation |
| `<backspace>` | Delete backward; `C-h` moves left and does not delete |

`C-l` and `<right>` move past the last character.  `RET` inserts a newline.  `C-b`, `C-f`, and `C-s` have no binding in Insert state.

## Matches and Escape

- `C-n` / `C-p` select the next and previous match while multiple cursors exist
  or a PDF search is active; otherwise they move by line.
- `C-S-n` / `C-S-p` skip a cursor match while cursors exist.
- In completion lists (Vertico and Corfu), `C-n` and `C-p` select next and previous, and `C-d` and `C-u` move half a page. `C-j` and `C-k` do not select. See [Motion rules](motion.md).
- `Esc` clears multiple cursors in Normal state, otherwise leaves a pending Evil state.
- `SPC s s` starts the search that fits the buffer: text search in ordinary
  buffers, whole-book search in EPUB, whole-document search in PDF, and file search
  in Dirvish. The old `/`, `?`, and global `M-s` search starters are retired.

## Leader groups (`SPC`, Normal and Visual)

| Key | Group | Examples |
| --- | --- | --- |
| `b` | Buffers | `b b` picker, `b i` ibuffer, `b I` actions, `b k` kill, `b r` recent, `b o/f/t` other window/frame/tab |
| `w` | Windows (existing menu) | `w w`/`W` cycle, `w v`/`x` split, `w o` only, `w d w` close |
| `m` | Bookmarks | `m m` picker, `m s` set, `m l` list |
| `f` | Files | `f f` find, `f s` save, `f w` save as, `f r` recent, `f d` Dirvish, `f u` the file's folder in dired, `f F` format |
| `p` | Projects (Projectile) | `p p` switch, `p e` envrc |
| `r` | Registers | `r l` load, `r s` store, `r r` pick |
| `y` | Yank history | `y` pick a kill |
| `SPC` | Commands | `SPC SPC` runs `execute-extended-command` (replaces `SPC SPC`) |
| `P` | Profiler menu | |
| `t` | Tasks | `t d` dashboard, `t r` shell task, `t k` cancel mount |
| `/` | Terminal | `/` opens `vterm` in another window |
| `s` | Search | `s s` context search, `s f` fff text, `s F` fff files, `s o` agenda text, `s i` Info search |
| `g` | Goto | `g l` lines, `g r` grep matches, `g i` symbols, `g d` definition, `g R` references, `g E j/k/K/J` compilation errors, `g h` EPUB highlights |
| `c` | Code | `c a` actions, `c R` rename, `c h/H` docs, `c e/E` diagnostics, `c c` reconnect |
| `C` | Compilation | `C r` compile, `C g` recompile, `C s` stop, `C v/V/E` Markdown previews |
| `M` | Multiple cursors | `M a` all matches, `M h` add at point, `M s/r` pause/resume, `M i/e` line start/end |
| `h` | Help | `h c` command history, `h m` man, `h i` Info, `h ?` mode commands |
| `j` | Jujutsu | `j l` log, `j d` dispatch |
| `u` | Undo history | `u u` visualize, `u s` save, `u l` load |
| `d` | Debug | `d` Dape menu outside Dirvish |
| `o` | Devices | `o m s` sync to Mac mini, `o m m` connect, `o a m/u` Android |
| `O` | Org | `O a` agenda, `O c` capture, `O n` notes, `O b` bibliography |
| `W` | Workspaces | existing menu |
| `'` | Mail | `mu4e` |

`SPC a` is reserved. `SPC ,` is the mode-local leader (below).

## Mode-local keys (`SPC ,`)

Each mode keeps its own `SPC` prefix (`leader/local-spc-map`), so keys it does not
define fall through to the shared groups.

- **Org and Markdown** share `b` bold, `i` italic, `c` inline code, `h` heading,
  `1`–`4` heading levels, `m` list item, `l` link, `f` footnote.
- **Org only:** `n`/`p` heading, `z` fold, `t` TODO, `+`/`-` priority, `T` tags,
  `s`/`d` schedule/deadline, `O`/`o` clock in/out, `r` refile, `a` archive,
  `B` citation, `I` note ID, `N` note tag, `A` alias.
- **Markdown only:** `q` blockquote, `P` preformatted, `<`/`>` promote/demote,
  `K`/`J` move, `U`/`W`/`R` links. Previews are `SPC C v`, `SPC C V`, `SPC C E`.
- **Image view:** `q` closes the image; `SPC` stays the leader, so `SPC f u` and `SPC SPC` work there.
- **EPUB:** `[`/`]` chapter, `SPC , w` width, `SPC , h`/`H` highlight, `SPC g h` highlights.
- **PDF:** `C-c` and `y` copy the selection, `Esc` clears, `w`/`b` move by word, `j`/`k` by line, `C-o`/`C-i` go back and forward in history, `SPC , h`/`w` fit height/width.
- **Dirvish:** `j`/`k` rows, `h`/`l` parent folder and open (as in dired), `C-o`/`C-i` history back and forward, `SPC d d` drag, `SPC d f` file manager, `SPC d h` hide rows, `SPC g j` jump to a name.

## Modes with their own `C-c` prefix

Org and Markdown move their `C-c` bindings under `SPC ,` (`leader/move-c-prefix`), so
`C-c` copies in those buffers. For example `C-c C-t` is `SPC , C-t`. Org's `C-c -`,
`C-c +`, Markdown's `C-c >`, and `C-c <` keep the shared keys `SPC , -`/`+`/`>`/`<`;
their original commands are parked on the Ctrl form (`SPC , C--` for `-`,
`SPC , C-+` for `+`, `SPC , C->` and `SPC , C-<` in Markdown).

These commands work in Normal state only: Insert state uses `SPC` as text, so leave Insert state and use
`SPC SPC` there. Compilation buffers move their `C-c` keys the same way.

## Dropped bindings

Commands outside the approved groups have no key and are reached with `SPC SPC`, for
example `C-x C-e`, `C-x C-x`, `C-x r` registers, `C-x n` narrowing, `C-x t` tabs,
`C-x v` version control, `C-x C-c` (use `SPC SPC save-buffers-kill-emacs`), `C-x C-z`,
`C-x C-j`, `C-c S` (use `SPC s f`), `C-c D`, `C-c e`, `C-c P`, `C-x C-h K`,
`C-x C-h g`, `C-x C-h D`, `C-c d` (use `dd`), `C-o`/`C-S-o` (use `o`/`O`), and
`C-x u` (use `C-z`).

## Pi and terminals

`/transcript` opens a read-only view of the active branch in an overlay, in both regular and fullscreen layouts. It renders messages as Markdown, uses the Vim motions with a column cursor, and `SPC s s` starts a search in it (`dotfiles/pi/agent/extensions/transcript/`). The prompt is modal (Insert and Normal modes); see the `modal-editor` package README.

Pi uses `C-z` for undo, has no suspend, copy-last-message, or double-`Ctrl+C` exit,
and no `Ctrl+V` paging. Kitty maps `ctrl+c` to copy the kitty selection or send Ctrl+C, `ctrl+shift+c` to interrupt only, and `ctrl+v` to paste (`modules/home/shell/kitty.nix`, deployed).

## Known gaps

- Checked by the user in kitty: copy (kitty selection and Emacs region, locally and over SSH), interrupt, paste, and Esc leaving insert state. Checked in batch: the test suite (`tests/run.el`).
- Not checked live: vterm and the task dashboard in a GUI or TTY (plan steps 6 and 7), and the `/transcript` view in regular and fullscreen Pi (step 15).
- Evil requires a string for `evil-toggle-key`; it is `<f20>` so `C-z` stays free.
- `gud` and Dape bind `C-x C-a` when they load; the config loads `gud` first and disables Dape's prefix.

## Terminal buffers

In `vterm` (Emacs state), `C-c` copies an active region and otherwise sends Ctrl+C to the shell, so interrupt works. `C-x` and `C-z` go to the shell, and `C-v` pastes (`modules/feat/process/terminal.el`). vterm's own map outranks the Emacs-state keys, so `C-h`, `C-j`, `C-k`, `C-l`, and `M-h`/`M-j`/`M-k`/`M-l` still reach the shell, and `C-h` stays help. The kitty side is deployed; see Pi and terminals above.

Terminal Esc comes through kitty's keyboard protocol (kkp). Evil's own terminal ESC interception is off (`evil-intercept-esc`), because it blocks kkp's Ctrl+C and Ctrl+Shift keys from being decoded.
