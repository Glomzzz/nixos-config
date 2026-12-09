# Commands and environment for every interactive shell, loaded as the overlay ".nu". ~/.nu links to this directory
# (modules/home/dotfiles/default.nix), and the nu_scripts dynamic-load hook (modules/home/shell/nushell.nix) runs
# overlay use ~/.nu as .nu once per shell. An edit takes effect in a new shell without a rebuild; overlay hide .nu
# unloads it. Export commands here with export def, environment with export-env.
