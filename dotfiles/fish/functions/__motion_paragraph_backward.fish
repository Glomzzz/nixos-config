# Move the command line cursor to the previous blank line.
function __motion_paragraph_backward --description 'Move the command line cursor to the previous blank line'
    commandline -C (__motion_paragraph_target backward (commandline | string collect) (commandline -C))
end
