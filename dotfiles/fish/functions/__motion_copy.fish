# Ctrl+C (copy): copy the selection to the clipboard and end it. With no selection, do nothing.
function __motion_copy --description 'Copy the selection to the clipboard and end it (Ctrl+C)'
    if set -q __motion_selecting
        # fish_clipboard_copy falls back to the whole line, so it runs only with text selected.
        if test -n "$(commandline -s)"
            fish_clipboard_copy
        end
        __motion_end
    end
end
