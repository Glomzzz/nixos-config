# Modal editor for pi

Vim-style modal editing for pi's prompt. Insert is the default mode. Normal mode has
motions, counts, operators, and undo. The keys match the motion standard in the
nixos-config repo (`dotfiles/emacs/docs/features/motion.md`), and you can change them.

Status: in use in nixos-config. Not yet published.

## Install

In this repo the extension is loaded from `~/.pi/agent/extensions/modal-editor/`
(`index.ts`). It replaces the prompt editor. The layout settings `editorPaddingX` and
`autocompleteMaxVisible` from `settings.json` still apply.

## Modes

**Insert** (default)

- `C-h`, `C-j`, `C-k`, `C-l`: left, down, up, right.
- `M-h` and `M-l`: previous and next word. `C-<left>` and `C-<right>` do the same.
- `M-<backspace>`: delete the word before the cursor (pi's editor does this).
- `M-j` and `M-k`: next and previous paragraph. `M-<` and `M->`: start and end of the text.
- `<escape>`: enters Normal when the agent is idle. While the agent runs, Escape goes to
  pi and interrupts it.
- Other keys go to pi, so pi's own bindings still work (for example `C-u` deletes to the
  start of the line and `C-w` deletes a word).

**Normal**

- Motions: `h j k l`, `C-h`, `C-j`, `C-<left>`, `C-<right>`, `w b e`, `W B E`,
  `0 ^ $`, `{ }`, `M-j M-k`, `gg G`, and `C-d C-u` (half page, 10 lines),
  `C-f C-b` (page, 20 lines).
- Operators with motions: `d`, `c`, `y`. Doubled: `dd`, `cc`, `yy`. Counts work before
  either.
- Edits: `x X D C Y`, `p P`, `u` (undo), `i a I A o O` (enter Insert mode).
- `Enter` submits in both modes. `C-q` clears the prompt when it has text, and quits pi when it is empty. `C-c`, `C-x`, `C-v`, `C-z`, and `C-g` go to pi.
- Pasted text goes straight into the prompt in Insert mode.

## Keys file

The defaults come from `dotfiles/motion/keys.json` (the shared motion actions) plus the
editor's own actions (`operator-*`, `delete-char`, `paste-*`, `insert-*`, and so on). They
live in `own-actions.ts`. The shared part is `shared-actions.ts`, generated from `dotfiles/motion/keys.json` by `gen-shared-actions.ts`: run `bun gen-shared-actions.ts` after editing the file. A test fails while the generated file is stale.

To change keys, write `modal-editor.json` in the pi agent directory (`~/.pi/agent/`), or
set `PI_MODAL_EDITOR_KEYS` to another path:

```json
{
  "actions": {
    "line-down": { "normal": ["j", "J"] },
    "page-down": { "normal": [] }
  }
}
```

- A state you list replaces that action's keys in that state. An empty list unbinds them.
- States: `normal`, `visual`, `motion`, `insert`, `completion`. This editor uses `normal`
  and `insert` today.
- Key notation: `h`, `C-h`, `M-j`, `<left>`, `C-<left>`, `gg`.
- Problems (unknown action or state, invalid key) are reported and do not stop the editor.
  Run `/modal-reload` after editing the file to reload it and see the problems.

## Limits

- Visual mode is not implemented. `v` does nothing.
- The editor has no viewport, so the scroll and page keys move the cursor by a fixed count.
- `H M L`, `%`, `C-e C-y`, `C-o C-i` are in the shared file but have no effect here.
- `u` undoes Normal-mode edits only. Typing in Insert mode uses pi's undo.
- In Insert mode `C-j` moves down, not a newline, and `C-k` moves up, not kill to line end.
  Use shift+enter for a newline (terminal support needed). Change the Insert keys in
  `modal-editor.json` if you want the older behaviour.

## Development

```sh
bun test
```

The tests cover key parsing, keymap validation and overrides, motions and operators,
controller modes and edits, and a check that the defaults match `dotfiles/motion/keys.json`.
