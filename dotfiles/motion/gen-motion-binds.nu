#!/usr/bin/env nu
# Writes dotfiles/nushell/motion-keys.nu from dotfiles/motion/keys.json and keyd.json: the bind lines for the
# shared keys at the nushell prompt.
# After editing keys.json or keyd.json, run:  nu dotfiles/motion/gen-motion-binds.nu
#
# Shift on a motion chord is a larger motion, not a selection (decision 0011). Selection comes from the keyd
# selection layer (M-SPC), which in kitty sends the Shift form of the arrow key keyd.json names for the motion
# (M-h sends S-Left). Those Shift forms are bound here to the same motion with select: true.

# Nushell events by action. edit is an EditCommand; han is its Chinese-word form (NU_HAN_WORD_MOTION=1); raw is
# an event written out; host runs a function from dotfiles/nushell/motion.nu. An action of keys.json with no entry
# here is bound to {send: none}, so reedline's own key on that chord does not fire by surprise.
# clear (Ctrl+G) is an until chain: Esc first, which closes an open completion menu and otherwise reports whether
# it had a selection to clear; then a selection collapses; then the line clears. Esc reports Inapplicable when
# there is no menu and no selection, so the chain falls through (reedline engine.rs, ReedlineEvent::Esc).
# Deletion does not reach the system clipboard (decision 0021): the Cut edits fill reedline's own cut buffer only.
const NU_EVENTS = {
    "char-left": {edit: "MoveLeft"},
    "char-right": {edit: "MoveRight"},
    "line-down": {edit: "MoveLineDown"},
    "line-up": {edit: "MoveLineUp"},
    "word-backward": {edit: "MoveWordLeft", han: "MoveHanWordLeft"},
    "word-forward": {edit: "MoveWordRight", han: "MoveHanWordRight"},
    "paragraph-backward": {host: "__motion_paragraph_backward"},
    "paragraph-forward": {host: "__motion_paragraph_forward"},
    "buffer-start": {edit: "MoveToStart"},
    "buffer-end": {edit: "MoveToEnd"},
    "line-indent-start": {edit: "MoveToLineNonBlankStart"},
    "line-code-end": {edit: "MoveToLineEnd"},
    "line-start": {edit: "MoveToLineStart"},
    "line-end": {edit: "MoveToLineEnd"},
    "select-line": {edit: "SelectLine"},
    "select-paragraph": {edit: "SelectAll"},
    "select-all": {edit: "SelectAll"},
    "delete-char-backward": {edit: "Backspace"},
    "delete-char-forward": {edit: "Delete"},
    "delete-word-backward": {edit: "BackspaceWord"},
    "delete-word-forward": {edit: "DeleteWord"},
    "delete-to-line-start": {edit: "CutFromLineStart"},
    "delete-to-line-end": {edit: "ClearToLineEnd"},
    "delete-line": {edit: "CutCurrentLine"},
    "undo": {edit: "Undo"},
    "redo": {edit: "Redo"},
    "history-search": {raw: "{send: SearchHistory}"},
    "region-navigation": {edit: "Backspace"},
    "clear": {raw: '{until: [{send: esc} {edit: CollapseSelection direction: Backward} {edit: Clear}]}'},
    "quit": {host: "__motion_quit"},
}

# Actions that dotfiles/nushell/clipboard.nu binds, or that keyd and kitty handle before nushell sees the key.
const ELSEWHERE = ["cut", "copy", "paste", "select-toggle", "region-content"]

# Completion-list keys (keys.json, state completion). Each is an until chain: the menu event runs when a menu is
# open, and with no menu the chain falls through to the next event. Config names are case-insensitive (reedline
# strum discriminants): menuaccept, menunext, menuprevious, menu, up, esc.
# completion-accept (Tab): menuaccept inserts the selected candidate without submitting; with no menu open, the
# menu opens. completion-next (Ctrl+N): menunext; with no menu open, the menu opens. completion-previous (Ctrl+P):
# menuprevious; with no menu open, Up moves through history. completion-cancel (Ctrl+G) is the clear chain.
const NU_COMPLETION_EVENTS = {
    "completion-next": {raw: '{until: [{send: menunext} {send: menu name: completion_menu}]}'},
    "completion-previous": {raw: '{until: [{send: menuprevious} {send: up}]}'},
    "completion-accept": {raw: '{until: [{send: menuaccept} {send: menu name: completion_menu}]}'},
}

# Selection forms of the keyd outputs that have no plain motion here: paragraph and page motions select to the
# ends of the command line, which is usually one paragraph.
const SELECT_FALLBACK = {
    "paragraph-backward": "MoveToStart",
    "paragraph-forward": "MoveToEnd",
    "page-up": "MoveToStart",
    "page-down": "MoveToEnd",
}

# The modifier name nushell uses for a set of modifier letters (C, A, S).
def nu-modifier [letters: list<string>] {
    let names = ([[l n]; [C control] [A alt] [S shift]] | where {|r| $r.l in $letters } | get n)
    if ($names | is-empty) { "none" } else { $names | str join "_" }
}

# Nushell key for a keys.json or keyd chord: C-, M- (keys.json Alt), A- (keyd Alt) and S- prefixes, then a
# printable character, <tab>, or a keyd key name (left, home, pageup...). An upper-case letter after M- is Alt+Shift.
# Returns null for chords nushell cannot bind reliably (shifted punctuation, SPC).
def nu-key [chord: string] {
    let parts = ($chord | parse --regex '^(?P<mods>(?:[CMAS]-)*)(?P<key>.+)$' | first)
    mut letters = ($parts.mods | split row "-" | where {|m| $m != "" } | each {|m| if $m == "M" { "A" } else { $m } })
    let key = $parts.key
    let special = {left: left, right: right, up: up, down: down, home: home, end: end, pageup: pageup, pagedown: pagedown, "<tab>": tab}
    if ($key in $special) {
        return $"modifier: (nu-modifier $letters), keycode: ($special | get $key)"
    }
    if ($key | str length) != 1 { return null }
    if ($key =~ '^[A-Z]$') {
        $letters = ($letters | append "S")
    } else if not ($key =~ '^[a-z0-9;,.\[\]]$') {
        return null
    }
    # Punctuation keycodes are quoted so the nushell parser reads [ ] ; , . as text.
    let code = (if ($key =~ '^[A-Za-z0-9]$') { $"char_($key)" } else { $"\"char_($key)\"" })
    $"modifier: (nu-modifier ($letters | uniq)), keycode: ($code)"
}

# The event text for an entry of NU_EVENTS, with select when asked.
def event-text [event: record, select: bool] {
    let cols = ($event | columns)
    let sel = (if $select { " select: true" } else { "" })
    if ("raw" in $cols) {
        $event.raw
    } else if ("edit" in $cols) {
        let plain = $"{edit: ($event.edit)($sel)}"
        if ("han" in $cols) {
            let han = $"{edit: ($event.han)($sel)}"
            $"\(if \($env.NU_HAN_WORD_MOTION? | default \"\"\) == \"1\" { ($han) } else { ($plain) }\)"
        } else {
            $plain
        }
    } else {
        $"{send: ExecuteHostCommand cmd: \"($event.host)\"}"
    }
}

def bind-line [name: string, key: string, event: string] {
    $"  {name: ($name), ($key), mode: emacs, event: ($event)}"
}

# The bind lines for the default state: each chord runs its action, or nothing.
def render-default [actions: record] {
    $actions | columns | sort | each {|action|
        if $action in $ELSEWHERE { [] } else {
            let event = ($NU_EVENTS | get -o $action)
            let text = (if $event == null { "{send: none}" } else { event-text $event false })
            ($actions | get $action | get -o default | default []) | each {|chord|
                let key = (nu-key $chord)
                if $key == null { [] } else { [(bind-line $"motion-($action)" $key $text)] }
            } | flatten
        }
    } | flatten
}

# The bind lines for the selection layer: the Shift form of each motion's keyd output selects.
def render-select [motion: record] {
    let rows = ($motion | columns | each {|action|
        let event = ($NU_EVENTS | get -o $action)
        let fallback = ($SELECT_FALLBACK | get -o $action)
        let usable = ($event != null and ("edit" in ($event | columns)))
        let ev = (if $usable { $event } else if $fallback != null { {edit: $fallback} } else { null })
        if $ev == null { [] } else { [{key: ("S-" + ($motion | get $action)), action: $action, event: $ev}] }
    } | flatten)
    # Two motions can share an output (Home for both line starts); the first in keys order wins.
    $rows | uniq-by key | each {|r|
        bind-line $"motion-($r.action)-select" (nu-key ($r.key | str replace -r '^S-(C-)?' 'S-$1' | str replace 'S-C-' 'C-S-')) (event-text $r.event true)
    }
}

def render-completion [actions: record] {
    $actions | columns | sort | each {|action|
        let event = ($NU_COMPLETION_EVENTS | get -o $action)
        if $event == null { [] } else {
            ($actions | get $action | get -o completion | default []) | each {|chord|
                [(bind-line $"motion-($action)" (nu-key $chord) $event.raw)]
            } | flatten
        }
    } | flatten
}

def render-nu [actions: record, motion: record] {
    let lines = ((render-default $actions) ++ (render-select $motion) ++ (render-completion $actions))
    (["# Generated by gen-motion-binds.nu from dotfiles/motion/keys.json and keyd.json. Do not edit by hand.", "$env.config.keybindings ++= ["] ++ $lines ++ ["]", ""]) | str join (char nl)
}

def main [] {
    let dir = $env.FILE_PWD
    let actions = (open --raw ($dir | path join "keys.json") | from json | get actions)
    let motion = (open --raw ($dir | path join "keyd.json") | from json | get motion)
    let nu_out = ($dir | path join ".." "nushell" "motion-keys.nu")
    render-nu $actions $motion | save -f --raw $nu_out
    print ("wrote " + $nu_out)
}
