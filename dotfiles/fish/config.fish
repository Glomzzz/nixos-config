# Interactive fish settings. modules/home/shell/fish.nix sources this file, so an edit takes effect in a new shell.
set --global fish_greeting
# The repo's functions come first, so a new function file needs no rebuild.
if not contains ~/nixos-config/dotfiles/fish/functions $fish_function_path
    set --prepend fish_function_path ~/nixos-config/dotfiles/fish/functions
end
fish_default_key_bindings
# Motion keys shared with Emacs and pi: dotfiles/motion/keys.json, generated into
# dotfiles/fish/motion-keys.fish by gen-motion-binds.ts.
source ~/nixos-config/dotfiles/fish/motion-keys.fish
source ~/nixos-config/dotfiles/fish/motion-selection.fish
# Ctrl+C, Ctrl+X and Ctrl+V act on the selection (motion-selection.fish). Clear is Ctrl+G and quit is Ctrl+Q (keys.json).
bind ctrl-c __motion_copy
bind ctrl-d delete-char
bind ctrl-x __motion_cut
bind ctrl-v __motion_paste
