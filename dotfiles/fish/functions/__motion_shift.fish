# Shift+motion (keys.json): start a selection when none is active, then move. With an active
# selection it only moves, so the anchor stays where the selection started.
function __motion_shift --description 'Start or extend the selection, then move (Shift+motion)'
    if not set -q __motion_selecting
        commandline -f begin-selection
        set -g __motion_selecting 1
    end
    if string match -q '__motion_*' -- $argv[1]
        $argv[1]
    else
        commandline -f $argv[1]
    end
end
