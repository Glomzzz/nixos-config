# End the selection that Shift+motion started (__motion_selecting). Copy, cut, paste and C-g end it.
function __motion_end --description 'End the selection started by Shift+motion'
    if set -q __motion_selecting
        commandline -f end-selection
        set -e __motion_selecting
    end
end
