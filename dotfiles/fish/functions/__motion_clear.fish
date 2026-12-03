# Ctrl+G (keys.json, clear): clear the command line, whether or not it has text.
function __motion_clear --description 'Clear the command line (Ctrl+G)'
    commandline -r ""
end
