# Fish bindings generated from the shared motion key file, dotfiles/motion/keys.json.
# Fish has no vi mode: every shared key goes in its default (Emacs-style) table.
# Shift on a motion key starts a selection and moves (C-h gives C-S-h, M-h gives M-H).
# A plain motion key keeps the selection; copy, cut, and C-g end it.
{lib}: let
  keys = (builtins.fromJSON (builtins.readFile ../../../dotfiles/motion/keys.json)).actions;

  commands = {
    char-left = "backward-char";
    char-right = "forward-char";
    line-down = "down-line";
    line-up = "up-line";
    word-backward = "backward-word";
    word-forward = "forward-word";
    paragraph-backward = "__motion_paragraph_backward";
    paragraph-forward = "__motion_paragraph_forward";
    line-start = "beginning-of-line";
    line-end = "end-of-line";
    buffer-start = "beginning-of-buffer";
    buffer-end = "end-of-buffer";
    clear = "__motion_clear";
    quit = "__motion_quit";
  };

  # Actions that edit or leave the line do not move, so they get no selection.
  editing = ["clear" "quit"];

  # Emacs notation to fish's: C-S-<key> is ctrl-shift-, C-<key> is ctrl-, M-<key> is alt-.
  fishKey = key: let
    ctrlShift = builtins.match "C-S-(.)" key;
    ctrl = builtins.match "C-(.)" key;
    meta = builtins.match "M-(.)" key;
  in
    if ctrlShift != null then "ctrl-shift-${builtins.head ctrlShift}"
    else if ctrl != null then "ctrl-${builtins.head ctrl}"
    else if meta != null then "alt-${builtins.head meta}"
    else key;

  # The shifted form of a motion key, or null when Shift makes no new key (M-< and M->).
  shifted = key: let
    ctrl = builtins.match "C-([a-z])" key;
    meta = builtins.match "M-([a-z])" key;
  in
    if ctrl != null then "C-S-${builtins.head ctrl}"
    else if meta != null then "M-${lib.toUpper (builtins.head meta)}"
    else null;

  bindsFor = action: key: let
    command = commands.${action};
    shiftedKey = shifted key;
    motion = !(builtins.elem action editing);
  in
    if motion then
      [
        "bind ${lib.escapeShellArg (fishKey key)} ${command}"
      ]
      ++ lib.optional (shiftedKey != null)
        "bind ${lib.escapeShellArg (fishKey shiftedKey)} begin-selection ${command}"
    else ["bind ${lib.escapeShellArg (fishKey key)} ${command}"];

  bindLines = lib.concatLists (lib.mapAttrsToList (action: states:
    lib.optionals (builtins.hasAttr action commands) (lib.concatLists (lib.mapAttrsToList (state: stateKeys:
      lib.optionals (state == "default")
        (lib.concatLists (map (key: bindsFor action key) stateKeys))
    ) states))
  ) keys);
in {
  fishBinds = lib.concatStringsSep "\n" bindLines;
}
