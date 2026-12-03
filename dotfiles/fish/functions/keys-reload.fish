# Regenerate the shared motion keys from dotfiles/motion/keys.json, then reload them: fish's binds in
# this shell, and Emacs's daemon. Emacs is restarted only when no file buffer has unsaved changes,
# because a restart drops them; `keys-reload --force` restarts anyway. Otherwise the keys are applied
# live. pi reads its generated actions only when it starts, so restart pi after a change.
function keys-reload --description 'Regenerate the shared motion keys, reload them, and restart the Emacs daemon'
    set --local repo ~/nixos-config
    set --local failed 0
    set --local force 0
    contains -- --force $argv; and set force 1

    for gen in dotfiles/fish/gen-motion-binds.ts dotfiles/pi/agent/extensions/modal-editor/gen-shared-actions.ts
        if not bun $repo/$gen
            echo "keys-reload: $gen failed" >&2
            set failed 1
        end
    end
    if test $failed -ne 0
        return 1
    end

    source $repo/dotfiles/fish/motion-keys.fish
    echo 'keys-reload: fish reloaded in this shell'

    if not emacsclient --eval t >/dev/null 2>&1
        echo 'keys-reload: no Emacs daemon running; Emacs reads keys.json when it starts'
    else
        set --local unsaved (emacsclient --eval '(cl-some (lambda (b) (and (buffer-file-name b) (buffer-modified-p b) t)) (buffer-list))' 2>/dev/null)
        if test "$unsaved" = t; and test $force -eq 0
            emacsclient --eval '(keys/apply-motion-keys)' >/dev/null 2>&1
            echo 'keys-reload: Emacs has unsaved file buffers, so the daemon is not restarted; the keys are applied live. Run keys-reload --force to restart anyway.'
        else
            if systemctl --user restart emacs
                echo 'keys-reload: Emacs daemon restarted'
            else
                echo 'keys-reload: restarting the Emacs daemon failed' >&2
                set failed 1
            end
        end
    end

    echo 'keys-reload: restart pi to load its new actions'
    return $failed
end
