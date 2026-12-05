#!/usr/bin/env nu
# Writes dotfiles/nushell/motion-keys.nu from dotfiles/motion/keys.json: the bind lines for the shared motion keys.
# After editing keys.json, run:  nu dotfiles/motion/gen-motion-binds.nu

# Actions that edit or leave the line do not move, so they get no selection.
const EDITING = ["clear", "quit"]

# Nushell events for the same actions. Shift on a plain motion key extends the selection (select: true).
# Host commands run the functions in dotfiles/nushell/motion.nu. Shift forms of host commands are omitted.
# keep is the plain form of a character or line move: with a selection it extends it, without one it moves
# (reedline KeepSelection edits, patched in pkgs/nushell.nix). Shift forms still use edit with select: true.
# paragraph-*: with a selection, collapse it toward the motion and stop; without one, move by paragraph. A host
# command in a list breaks reedline input, so this uses until. clear (Ctrl+G) is an until chain: Esc first, which
# closes an open completion menu and otherwise reports whether it had a selection to clear; then a selection
# collapses; then the line clears. Esc reports Inapplicable when there is no menu and no selection, so the chain
# falls through (reedline engine.rs, ReedlineEvent::Esc).
const NU_EVENTS = {
    "char-left": {edit: "MoveLeft", keep: "MoveLeftKeepSelection"},
    "char-right": {edit: "MoveRight", keep: "MoveRightKeepSelection"},
    "line-down": {edit: "MoveLineDown", keep: "MoveLineDownKeepSelection"},
    "line-up": {edit: "MoveLineUp", keep: "MoveLineUpKeepSelection"},
    "word-backward": {edit: "MoveWordLeft", han: "MoveHanWordLeft"},
    "word-forward": {edit: "MoveWordRight", han: "MoveHanWordRight"},
    "paragraph-backward": {raw: '{until: [{edit: CollapseSelection direction: Backward} {send: ExecuteHostCommand cmd: "__motion_paragraph_backward"}]}'},
    "paragraph-forward": {raw: '{until: [{edit: CollapseSelection direction: Forward} {send: ExecuteHostCommand cmd: "__motion_paragraph_forward"}]}'},
    "line-start": {edit: "MoveToLineStart"},
    "line-end": {edit: "MoveToLineEnd"},
    "buffer-start": {edit: "MoveToStart"},
    "buffer-end": {edit: "MoveToEnd"},
    "clear": {raw: '{until: [{send: esc} {edit: CollapseSelection direction: Backward} {edit: Clear}]}'},
    "quit": {host: "__motion_quit"},
}

# Completion-list keys (keys.json, state completion). Each is an until chain: the menu event runs when a menu is
# open, and with no menu the chain falls through to the next event. Config names are case-insensitive (reedline
# strum discriminants): menuaccept, menunext, menuprevious, menu, up, esc.
# completion-accept (Tab): menuaccept inserts the selected candidate without submitting (reedline MenuAccept, and
# Enter does the same when a menu is open); with no menu open, the menu opens.
# completion-next (Ctrl+N): menunext moves to the next candidate; with no menu open, the menu opens.
# completion-previous (Ctrl+P): menuprevious moves up; with no menu open, Up moves through history.
# completion-cancel (Ctrl+G) has no entry of its own: it is the clear chain above, whose Esc closes an open menu.
const NU_COMPLETION_EVENTS = {
    "completion-next": {raw: '{until: [{send: menunext} {send: menu name: completion_menu}]}'},
    "completion-previous": {raw: '{until: [{send: menuprevious} {send: up}]}'},
    "completion-accept": {raw: '{until: [{send: menuaccept} {send: menu name: completion_menu}]}'},
}

# The shifted form of a motion key, or null when Shift makes no new key (M-< and M->).
def shifted-key [key: string] {
    if ($key =~ '^C-M-[a-z]$') {
        let rest = ($key | str substring 4..)
        "C-M-S-" + $rest
    } else if ($key =~ '^C-[a-z]$') {
        let rest = ($key | str substring 2..)
        "C-S-" + $rest
    } else if ($key =~ '^M-[a-z]$') {
        let rest = ($key | str substring 2..)
        "M-" + ($rest | str upcase)
    } else {
        null
    }
}

# Nushell key for an Emacs key: <tab> is Tab, C-M-<key> is control and alt, C-M-S-<key> adds shift, C-S-<key>
# and C-<key> are control, M-<key> is alt, and M-<Key> adds shift.
def nu-key [key: string] {
    if ($key == '<tab>') {
        "modifier: none, keycode: tab"
    } else if ($key =~ '^C-M-S-[a-z]$') {
        let ch = ($key | str substring 6..)
        "modifier: control_alt_shift, keycode: char_" + $ch
    } else if ($key =~ '^C-M-[a-z]$') {
        let ch = ($key | str substring 4..)
        "modifier: control_alt, keycode: char_" + $ch
    } else if ($key =~ '^C-S-.$') {
        let ch = ($key | str substring 4..)
        "modifier: control_shift, keycode: char_" + $ch
    } else if ($key =~ '^C-.$') {
        let ch = ($key | str substring 2..)
        "modifier: control, keycode: char_" + $ch
    } else if ($key =~ '^M-[A-Z]$') {
        let ch = ($key | str substring 2..)
        "modifier: alt_shift, keycode: char_" + $ch
    } else if ($key =~ '^M-.$') {
        let ch = ($key | str substring 2..)
        "modifier: alt, keycode: char_" + $ch
    } else {
        error make {msg: ("unsupported key: " + $key)}
    }
}

# The plain event: a move that has a KeepSelection form uses it.
def plain-event [event: record] {
    if ("keep" in ($event | columns)) {
        $event | upsert edit $event.keep | reject keep
    } else {
        $event
    }
}

# One nushell bind line. A raw event is used as written; an edit event becomes {edit: ...}, with select when the
# event sets it; a host event sends ExecuteHostCommand.
def nu-bind [name: string, key: string, event: record] {
    let han = ($event | get -o han)
    let cols = ($event | columns)
    let body = if ("raw" in $cols) {
        $event.raw
    } else if ("edit" in $cols) {
        if ("select" in $cols) {
            "{edit: " + $event.edit + " select: true}"
        } else {
            "{edit: " + $event.edit + "}"
        }
    } else {
        '{send: ExecuteHostCommand cmd: "' + $event.host + '"}'
    }
    let prefix = "  {name: " + $name + ", " + (nu-key $key) + ", mode: emacs, event: "
    if $han == null {
        $prefix + $body + "}"
    } else {
        let alternative = ($body | str replace $event.edit $han)
        $prefix + '(if ($env.NU_HAN_WORD_MOTION? | default "") == "1" { ' + $alternative + ' } else { ' + $body + ' })}'
    }
}

# The bind lines for the motion actions (state default).
def render-motions [actions: record] {
    $actions | columns | sort | each {|action|
        let event = ($NU_EVENTS | get -o $action)
        if $event == null {
            []
        } else {
            let keys = ($actions | get $action | get -o default | default [])
            $keys | each {|key|
                let cols = ($event | columns)
                let plain_line = (nu-bind ("motion-" + $action) $key (plain-event $event))
                let shifted = (shifted-key $key)
                if (("edit" in $cols) and (not ($action in $EDITING)) and ($shifted != null)) {
                    [$plain_line, (nu-bind ("motion-" + $action + "-select") $shifted ($event | merge {select: true}))]
                } else {
                    [$plain_line]
                }
            } | flatten
        }
    } | flatten
}

# The bind lines for the completion-list actions (state completion). Actions with no entry in
# NU_COMPLETION_EVENTS get no line.
def render-completion [actions: record] {
    $actions | columns | sort | each {|action|
        let event = ($NU_COMPLETION_EVENTS | get -o $action)
        if $event == null {
            []
        } else {
            let keys = ($actions | get $action | get -o completion | default [])
            $keys | each {|key| [(nu-bind ("motion-" + $action) $key $event)] } | flatten
        }
    } | flatten
}

def render-nu [actions: record] {
    let lines = ((render-motions $actions) ++ (render-completion $actions))
    (["# Generated by gen-motion-binds.nu from dotfiles/motion/keys.json. Do not edit by hand.", "$env.config.keybindings ++= ["] ++ $lines ++ ["]", ""]) | str join (char nl)
}

def main [] {
    let dir = $env.FILE_PWD
    let actions = (open --raw ($dir | path join "keys.json") | from json | get actions)
    let nu_out = ($dir | path join ".." "nushell" "motion-keys.nu")
    render-nu $actions | save -f --raw $nu_out
    print ("wrote " + $nu_out)
}
