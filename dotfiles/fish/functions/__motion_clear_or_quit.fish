# Ctrl+Q: clear the command line when it has text, otherwise exit fish.
function __motion_clear_or_quit --description 'Clear the command line when it has text (Ctrl+Q), otherwise exit fish'
    if test -n "$(commandline)"
        commandline -r ""
    else
        exit
    end
end
