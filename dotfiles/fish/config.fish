# Interactive fish settings, sourced from the Nix-managed config.fish (modules/home/shell/fish.nix).
set --global fish_greeting
fish_default_key_bindings
# Motion keys shared with Emacs and pi: dotfiles/motion/keys.json, generated into motion-keys.fish.
source $__fish_config_dir/motion-keys.fish
# Ctrl+C does nothing here.  Clear is Ctrl+G and quit is Ctrl+Q (keys.json).
bind ctrl-c __motion_copy
bind ctrl-d delete-char
bind ctrl-x __motion_cut
