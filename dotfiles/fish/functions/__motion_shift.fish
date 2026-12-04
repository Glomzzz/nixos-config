# Shift+motion (keys.json): start a selection when none is active, then move. With an active
# selection it only moves, so the anchor stays where the selection started.
function __motion_shift --description 'Start or extend the selection, then move (Shift+motion)'
    if not __motion_has_selection
        commandline -f begin-selection
    end
    set -g __motion_selecting 1
    if string match -q '__motion_*' -- $argv[1]
        $argv[1]
    else
        commandline -f $argv[1]
    end
end
