# End the selection, if fish has one. Copy, cut, paste and C-g end it.
function __motion_end --description 'End the selection'
    commandline -f end-selection
    if set -q __motion_selecting
        set -e __motion_selecting
    end
end
