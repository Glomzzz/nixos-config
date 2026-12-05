# Prompt editor for pi

The keys for pi's prompt editor, in the same style as Emacs and nushell. The keys come from
`dotfiles/motion/keys.json`, so they match the motion standard in the nixos-config repo
(`docs/motion-keys.md`). You can change them. There are no modes.

Status: in use in nixos-config. Not yet published.

## Install

In this repo the extension is loaded from `~/.pi/agent/extensions/modal-editor/`
(`index.ts`). It replaces the prompt editor. The layout settings `editorPaddingX` and
`autocompleteMaxVisible` from `settings.json` still apply.

## Keys

- `C-h`, `C-l`: left and right. `C-j`, `C-k`: down and up.
- `M-h` and `M-l`: previous and next word. CJK runs use Jieba boundaries via the shared local helper; non-Han text keeps the existing word motion, and missing or slow segmentation falls back without blocking the key path. `M-j` and `M-k`: next and previous paragraph.
- `C-M-h` and `C-M-l`: start and end of the line (Ctrl+Alt+H and Ctrl+Alt+L). The end is past the last character.
- `C-M-k` and `C-M-j`: start and end of the text (Ctrl+Alt+K and Ctrl+Alt+J).
- `C-g`: ends a selection. Without one, it clears the prompt when it has text.
- `C-q`: quits pi when the prompt is empty. With text it does nothing.
- Shift on a motion key selects: `C-S-h`, `C-S-l`, `C-M-S-h`, `C-M-S-l`, `M-H`, `M-L`, and so on.
  A plain motion keeps the selection. `C-c` copies the selection and ends it, and `C-x` cuts it.
  Text, a paste, Backspace, and Delete replace the selection.
- Completion, while the candidate list is shown: `C-n` and `C-p` move down and up, Tab applies the
  selected candidate, and `C-g` closes the list. With the list closed, `C-n` opens it (Tab), and `C-p`
  moves up through the prompt history, as the Up arrow does.
- Everything else goes to pi, so Escape, Enter, `C-v`, `C-z`, and pi's own bindings work as before.
  While the agent runs, Escape interrupts it.

## Keys file

The defaults come from `dotfiles/motion/keys.json`, generated into `shared-actions.ts` by
`gen-shared-actions.nu`. After editing `keys.json`, run `nu gen-shared-actions.nu`. A test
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
- States: `default` (the motion keys, outside the list) and `completion` (the candidate-list keys above).
- Key notation: `h`, `C-h`, `C-M-h`, `C-M-S-h`, `M-j`, `<left>`, `C-<left>`, `<tab>`, `C-<tab>`, `M-<`.
- Problems (unknown action or state, invalid key) are reported and do not stop the editor.
  Run `/modal-reload` after editing the file to reload it and see the problems.

## Limits

- No Vim modes, operators, counts, or visual mode.
- The selection has only the keys above: no word or line selection commands.
- Undo and paste are pi's own.

## Development

```sh
bun test
```

The tests cover key parsing, keymap validation and overrides, the cursor motions, the selection
and its highlight, the Ctrl+G and Ctrl+Q keys, and a check that the defaults match `dotfiles/motion/keys.json`.
The candidate-list keys are not covered by a test: they need the pi TUI.
