# Opens Emacs mu4e in a new GUI frame and returns at once (the fish version, dotfiles/fish/functions/email.fish).
# emc/open-mail shows mu4e at once and falls back to the whole window if the frame refuses to split
# (modules/core/emc.el).
def email [] {
    let emc = ($env.HOME | path join ".local/bin/emc")
    ^$emc --create-frame --no-wait --eval '(emc/open-mail)'
}
