# Fish bindings generated from the shared motion key file, dotfiles/motion/keys.json.
# Only actions fish can run get a binding; visual and motion states map to fish's
# vi modes where fish has them.  Completion keys stay with fish's own pager.
{lib}: let
  keys = (builtins.fromJSON (builtins.readFile ../../../dotfiles/motion/keys.json)).actions;

  commands = {
    char-left = "backward-char";
    char-right = "forward-char";
    line-down = "down-line";
    line-up = "up-line";
    word-forward = "forward-word";
    word-backward = "backward-word";
    WORD-forward = "forward-bigword";
    WORD-backward = "backward-bigword";
    insert-word-forward = "forward-word";
    insert-word-backward = "backward-word";
    word-delete-backward = "backward-kill-word";
    ctrl-word-forward = "forward-word";
    ctrl-word-backward = "backward-word";
    line-start = "beginning-of-line";
    line-end = "end-of-line";
    paragraph-forward = "__motion_paragraph_forward";
    paragraph-backward = "__motion_paragraph_backward";
    clear = "__motion_clear_or_quit";
  };

  modes = {
    normal = "default";
    visual = "visual";
    insert = "insert";
  };

  # Emacs notation to fish's: C-x and C-<key> become ctrl-, C-S-x becomes ctrl-shift-x, M-x and M-<key> become alt-.
  fishKey = key: let
    ctrlShift = builtins.match "C-S-(.)" key;
    ctrlBracket = builtins.match "C-<(.*)>" key;
    ctrl = builtins.match "C-(.)" key;
    meta = builtins.match "M-(.)" key;
    metaBracket = builtins.match "M-<(.*)>" key;
  in
    if ctrlShift != null then "ctrl-shift-${builtins.head ctrlShift}"
    else if ctrlBracket != null then "ctrl-${builtins.head ctrlBracket}"
    else if ctrl != null then "ctrl-${builtins.head ctrl}"
    else if metaBracket != null then "alt-${builtins.head metaBracket}"
    else if meta != null then "alt-${builtins.head meta}"
    else key;

  bindLines = lib.concatLists (lib.mapAttrsToList (action: states:
    lib.optionals (builtins.hasAttr action commands) (lib.concatLists (lib.mapAttrsToList (state: stateKeys:
      lib.optionals (builtins.hasAttr state modes)
        (map (key: "bind -M ${modes.${state}} ${lib.escapeShellArg (fishKey key)} ${commands.${action}}")
          stateKeys)
    ) states))
  ) keys);
in {
  fishBinds = lib.concatStringsSep "\n" bindLines;
}
