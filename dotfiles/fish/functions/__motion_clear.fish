# Ctrl+G (keys.json, clear): end the selection when there is one; otherwise clear the command line.
function __motion_clear --description 'End the selection, or clear the command line (Ctrl+G)'
    if test -n "$(commandline -s)"
        commandline -f end-selection
    else
        commandline -r ""
    end
end
