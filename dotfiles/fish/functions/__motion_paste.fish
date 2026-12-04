# Ctrl+V (paste): replace the selection with the clipboard. kitty sends Ctrl+V to fish only at the
# prompt (dotfiles/kitty/kitty.conf); elsewhere kitty pastes by itself.
function __motion_paste --description 'Replace the selection with the clipboard (Ctrl+V)'
    if set -q __motion_selecting
        if test -n "$(commandline -s)"
            commandline -f kill-selection
        end
        __motion_end
    end
    fish_clipboard_paste
end
