# Clipboard keys from the fish motion selection. Ctrl+C, Ctrl+X and Ctrl+V act on the selection
# through nushell's system-clipboard edits, so nushell must be built with the system-clipboard feature
# (modules/home/shell/nushell.nix). With no selection they do nothing.
$env.config.keybindings ++= [
  {name: clipboard-copy, modifier: control, keycode: char_c, mode: emacs, event: {edit: CopySelectionSystem}}
  {name: clipboard-cut, modifier: control, keycode: char_x, mode: emacs, event: {edit: CutSelectionSystem}}
  {name: clipboard-paste, modifier: control, keycode: char_v, mode: emacs, event: {edit: PasteSystem}}
]
