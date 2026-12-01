function email --description 'Open Emacs mu4e mail in a new GUI frame'
    $HOME/.local/bin/emc --create-frame --no-wait --eval '(emc/open-mail)'
end
