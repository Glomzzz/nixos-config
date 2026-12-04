# Ctrl+G (keys.json, clear): end an active selection and keep its text; without one, clear the command line.
function __motion_clear --description 'End the selection, or clear the command line (Ctrl+G)'
    if __motion_has_selection
        __motion_end
    else
        commandline -r ""
    end
end
