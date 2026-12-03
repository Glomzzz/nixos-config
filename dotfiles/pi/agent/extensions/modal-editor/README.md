# Prompt editor for pi

The keys for pi's prompt editor, in the same style as Emacs and fish. The keys come from
`dotfiles/motion/keys.json`, so they match the motion standard in the nixos-config repo
(`dotfiles/emacs/docs/features/motion.md`). You can change them. There are no modes.

Status: in use in nixos-config. Not yet published.

## Install

In this repo the extension is loaded from `~/.pi/agent/extensions/modal-editor/`
(`index.ts`). It replaces the prompt editor. The layout settings `editorPaddingX` and
`autocompleteMaxVisible` from `settings.json` still apply.

## Keys

- `C-h`, `C-l`: left and right. `C-j`, `C-k`: down and up.
- `M-h` and `M-l`: previous and next word. `M-j` and `M-k`: next and previous paragraph.
- `C-a` and `C-e`: start and end of the line. The end is past the last character.
- `M-<` and `M->`: start and end of the text.
- `C-g`: clears the prompt when it has text.
- `C-q`: quits pi when the prompt is empty. With text it does nothing.
- Everything else goes to pi, so Escape, Enter, `C-c`, `C-x`, `C-v`, `C-z`, and pi's own
  bindings work as before. While the agent runs, Escape interrupts it.

Shift on a motion key selects in Emacs and fish. This editor has no selection yet, so Shift
does nothing here.

## Keys file

The defaults come from `dotfiles/motion/keys.json`, generated into `shared-actions.ts` by
`gen-shared-actions.ts`. After editing `keys.json`, run `bun gen-shared-actions.ts`. A test
fails while the generated file is stale.

To change keys, write `modal-editor.json` in the pi agent directory (`~/.pi/agent/`), or
set `PI_MODAL_EDITOR_KEYS` to another path:

```json
{
  "actions": {
    "line-down": { "default": ["J"] },
    "buffer-end": { "default": [] }
  }
}
```

- A state you list replaces that action's keys in that state. An empty list unbinds them.
- States: `default` (every key this editor handles) and `completion` (not used here yet).
- Key notation: `h`, `C-h`, `M-j`, `<left>`, `C-<left>`, `M-<`.
- Problems (unknown action or state, invalid key) are reported and do not stop the editor.
  Run `/modal-reload` after editing the file to reload it and see the problems.

## Limits

- No Vim modes, operators, counts, or visual mode.
- No selection: Shift does nothing here, because pi's editor has no selection.
- Undo and paste are pi's own.

## Development

```sh
bun test
```

The tests cover key parsing, keymap validation and overrides, the cursor motions, the
Ctrl+G and Ctrl+Q keys, and a check that the defaults match `dotfiles/motion/keys.json`.
