# Emacs vterm integration: the nushell port of emacs-vterm.fish (elpa vterm, etc/emacs-vterm.fish).
# config.nu loads this in every session; it does nothing unless INSIDE_EMACS is vterm.
#
# vterm_printf sends an escape sequence that emacs-libvterm reads. vterm_cmd runs an Emacs command listed in
# vterm-eval-cmds, for example vterm_cmd message "HI". vterm_prompt_end reports the directory and marks the
# end of the prompt (OSC 51;A). The fish version prints that marker after the prompt; the nushell hook prints it
# before each prompt, because nushell has no hook after the prompt text.

def vterm_printf [payload: string] {
    let esc = (char --unicode "1b")
    let bel = (char --unicode "07")
    let term = ($env | get -o TERM | default "")
    if (($env | get -o TMUX | default "") | is-not-empty) and ($term =~ 'screen|tmux') {
        # tmux must pass the sequence through
        print -n $"($esc)Ptmux;($esc)($esc)]($payload)($bel)($esc)\\"
    } else if ($term | str starts-with "screen") {
        print -n $"($esc)P($esc)]($payload)($bel)($esc)\\"
    } else {
        print -n $"($esc)]($payload)($esc)\\"
    }
}

def vterm_cmd [...args: string] {
    let elisp = ($args | each {|a| '"' + ($a | str replace -a '\' '\\' | str replace -a '"' '\"') + '"' } | str join " ")
    vterm_printf ("51;E" + $elisp)
}

def vterm_prompt_end [] {
    let user = (^whoami | str trim)
    let host = (^hostname | str trim)
    vterm_printf $"51;A($user)@($host):($env.PWD)"
}

# Pre-prompt hook (config.nu). Does nothing outside Emacs vterm.
def __vterm_pre_prompt [] {
    if ($env | get -o INSIDE_EMACS | default "") == "vterm" {
        vterm_prompt_end
    }
}
