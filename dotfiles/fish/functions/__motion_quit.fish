# Ctrl+Q (keys.json, quit): exit fish when the command line is empty; with text, do nothing.
function __motion_quit --description 'Exit fish when the command line is empty (Ctrl+Q)'
    if test -z "$(commandline)"
        exit
    end
end
