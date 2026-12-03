# Ctrl+C (copy): copy the selection to the clipboard and end it. With no selection, do nothing.
function __motion_copy --description 'Copy the selection to the clipboard and end it (Ctrl+C)'
    if test -n "$(commandline -s)"
        fish_clipboard_copy
        commandline -f end-selection
    end
end
