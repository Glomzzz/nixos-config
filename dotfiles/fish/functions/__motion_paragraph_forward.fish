# Move the command line cursor to the next blank line.
function __motion_paragraph_forward --description 'Move the command line cursor to the next blank line'
    commandline -C (__motion_paragraph_target forward (commandline | string collect) (commandline -C))
end
