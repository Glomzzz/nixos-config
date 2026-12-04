# Whether a selection is active: started by Shift+motion (__motion_selecting), or any other
# command that left selected text. A selection with no text, at the anchor, is still active by the flag.
function __motion_has_selection --description 'Whether a selection is active'
    if set -q __motion_selecting
        return 0
    end
    test -n "$(commandline -s)"
end
