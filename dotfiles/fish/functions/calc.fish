# Win+; and Win+' (dotfiles/niri/config.kdl) run these through fish, since niri
# spawns argv directly. Each opens a new GUI frame and returns at once.
# emc/open-calc waits 0.3 s for a brand-new frame to settle; emc/open-mail
# shows mu4e at once and falls back to the whole window if the frame refuses
# to split (both in modules/core/emc.el).
function calc --description 'Open Emacs calc in a new GUI frame'
    $HOME/.local/bin/emc --create-frame --no-wait --eval '(emc/open-calc)'
end
