# Leader keys

The leader is `C-SPC`. The Emacs config is non-modal, so it works in every buffer. It replaces the
Evil `SPC` leader. `C-SPC SPC` runs `M-x`. Help is under `F1`.

The groups are bound in `modules/feat/editing/leader.el` and the feature files. The bindings below were
checked in the running daemon with `key-binding`.

## Groups

| Key | Group | Bindings |
| --- | --- | --- |
| `b` | Buffers | `b` picker (`consult-buffer`), `i` ibuffer, `I` action menu, `k` kill, `r` buffer menu, `o` `f` `t` pick in another window, frame, or tab |
| `w` | Windows | Opens the window menu. Its keys (`w`, `v`, `x`, `o`, `d`) are the menu's own, not global bindings |
| `m` | Bookmarks | `m` picker, `s` set, `l` list |
| `f` | Files | `f` find, `s` save, `w` save as, `r` recent, `d` Dirvish (`dirvish-dwim`), `u` the file's folder in dired (`dired-jump`), `F` format buffer |
| `p` | Projects | `p` switch project, `e` envrc menu |
| `r` | Registers | `l` load, `s` store, `r` pick |
| `k` | Kill | `l` kill the whole line, with its newline (`kill-whole-line`) |
| `y` | Yank | `y` pick a kill (`consult-yank-pop`) |
| `SPC` | Commands | `execute-extended-command` |
| `P` | Profiler | Profiler menu |
| `t` | Tasks | `d` dashboard, `r` run a shell task, `k` cancel a background mount operation |
| `/` | Terminal | `vterm` in another window |
| `s` | Search | `s` context search, `f` grep (fff), `F` find file (fff), `o` agenda text search, `i` Info search |
| `g` | Goto | `l` line, `r` grep match, `i` imenu symbol, `d` peek definition, `R` peek references, `h` EPUB highlights |
| `c` | Code | `a` code actions, `R` rename, `h` symbol info, `H` doc buffer, `e` buffer diagnostics, `E` project diagnostics, `c` reconnect Eglot |
| `C` | Compilation | `r` compile, `g` recompile, `s` stop |
| `M` | Multiple cursors | `a` all matches, `s` all in region, `e` edit lines |
| `h` | Help | `c` command history, `m` man, `i` Info, `?` mode commands |
| `j` | Jujutsu | `l` log, `d` dispatch |
| `u` | Undo history | `u` visualize, `s` save, `l` load |
| `d` | Debug | Dape menu |
| `o` | Devices | `m s` sync to Mac mini, `m m` connect to Mac mini, `a m` mount Android, `a u` unmount Android |
| `O` | Org | `a` agenda menu, `c` capture, `n` notes menu, `b` bibliography menu |
| `W` | Workspaces | Workspace menu |
| `'` | Mail | `mu4e` |

## Not bound

These had keys in the old Evil layout and have no binding under `C-SPC` now:

- `C-SPC e`.
- `C-SPC M h`, `M r`, and `M i`, the multiple-cursor keys.
- `C-SPC C v`, `C V`, and `C E`, the Markdown preview keys. They were listed in the old Evil page.

## Mode-local keys (`C-SPC ,`)

A mode that defines its own leader keys binds them under `C-SPC ,` (`leader/define-local`). Keys the
mode does not define fall through to the shared groups above. Each mode's keys are in its feature file.

Modes that had their own `C-c` prefix have it moved under `C-SPC ,` (`leader/move-c-prefix`), so `C-c`
copies in every buffer.

## Commit and abort

Wdired and the other commit prompts commit with `C-SPC C-c` and abort with `C-SPC C-k`. `C-c` stays copy
in every buffer.

## Dropped bindings

Commands with no leader group are reached through `C-SPC SPC` (`M-x`). Examples from the old Evil
layout: `C-x C-e`, `C-x C-x`, `C-x r` registers, `C-x n` narrowing, `C-x t` tabs, `C-x v` version
control, and `C-x u` (use `C-z`).
