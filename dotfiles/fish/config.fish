# Interactive fish settings, sourced from the Nix-managed config.fish (modules/home/shell/fish.nix).
set --global fish_greeting
fish_vi_key_bindings
# Motion keys shared with Emacs and pi: dotfiles/motion/keys.json, generated into motion-keys.fish.
source $__fish_config_dir/motion-keys.fish
# Ctrl+C and Ctrl+D neither clear nor quit here: clear and quit are Ctrl+Q (keys.json).
bind -M default ctrl-c 'commandline -f repaint'
bind -M insert ctrl-c 'commandline -f repaint'
bind -M visual ctrl-c 'commandline -f repaint'
bind -M default ctrl-d 'commandline -f repaint'
bind -M insert ctrl-d delete-char
bind -M visual ctrl-d 'commandline -f repaint'
