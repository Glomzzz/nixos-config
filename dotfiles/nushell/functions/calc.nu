# Opens Emacs calc in a new GUI frame and returns at once (the fish version, dotfiles/fish/functions/calc.fish).
# emc/open-calc waits 0.3 s for a brand-new frame to settle (modules/core/emc.el).
def calc [] {
    let emc = ($env.HOME | path join ".local/bin/emc")
    ^$emc --create-frame --no-wait --eval '(emc/open-calc)'
}
