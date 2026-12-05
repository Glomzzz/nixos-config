# Regenerates the shared motion keys, then applies them in Emacs. Emacs restarts only when no file buffer has
# unsaved changes, unless --force (the fish version, dotfiles/fish/functions/keys-reload.fish). pi reads its
# actions only when it starts.
#
# Nushell cannot re-source its keybindings from a function: source takes a literal path at parse time. New
# shells read the regenerated dotfiles/nushell/motion-keys.nu; an open shell needs
#   source ~/nixos-config/dotfiles/nushell/motion-keys.nu
def keys-reload [--force] {
    let repo = ($env.HOME | path join "nixos-config")
    mut failed = false

    for gen in ["dotfiles/fish/gen-motion-binds.nu", "dotfiles/pi/agent/extensions/modal-editor/gen-shared-actions.ts"] {
        let script = ($repo | path join $gen)
        let r = if ($gen | str ends-with ".nu") {
            ^nu --no-config-file $script | complete
        } else {
            ^bun $script | complete
        }
        if $r.exit_code != 0 {
            print -e $"keys-reload: ($gen) failed"
            print -e $r.stderr
            $failed = true
        }
    }
    if $failed {
        error make {msg: "keys-reload: generation failed"}
    }
    print "keys-reload: motion keys regenerated"
    print "keys-reload: an already open nushell needs: source ~/nixos-config/dotfiles/nushell/motion-keys.nu"

    let alive = ((^emacsclient --eval t | complete).exit_code == 0)
    if not $alive {
        print "keys-reload: no Emacs daemon running; Emacs reads keys.json when it starts"
    } else {
        let unsaved = (^emacsclient --eval '(cl-some (lambda (b) (and (buffer-file-name b) (buffer-modified-p b) t)) (buffer-list))' | complete | get stdout | str trim)
        if $unsaved == "t" and (not $force) {
            ^emacsclient --eval '(keys/apply-motion-keys)' | complete | ignore
            print "keys-reload: Emacs has unsaved file buffers, so the daemon is not restarted; the keys are applied live. Run keys-reload --force to restart anyway."
        } else {
            let restart = (^systemctl --user restart emacs | complete)
            if $restart.exit_code == 0 {
                print "keys-reload: Emacs daemon restarted"
            } else {
                print -e "keys-reload: restarting the Emacs daemon failed"
                error make {msg: "keys-reload: Emacs restart failed"}
            }
        }
    }
    print "keys-reload: restart pi to load its new actions"
}
