# Emacs vterm integration. Sourced last, after the prompt setup (fish.nix shellInitLast).
if test "$INSIDE_EMACS" = vterm; and set --query EMACS_VTERM_PATH
    set --local vterm_fish "$EMACS_VTERM_PATH/etc/emacs-vterm.fish"
    if test -r "$vterm_fish"
        source "$vterm_fish"
    end
end
