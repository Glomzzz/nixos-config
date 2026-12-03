# Ctrl+X (cut): copy the selection to the clipboard and delete it. With no selection, do nothing.
function __motion_cut --description 'Cut the selection to the clipboard (Ctrl+X)'
    if test -n "$(commandline -s)"
        fish_clipboard_copy
        commandline -f kill-selection
        commandline -f end-selection
    end
end
