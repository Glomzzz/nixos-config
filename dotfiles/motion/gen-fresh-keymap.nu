# Renders dotfiles/motion/keys.json into Fresh's keybinding config (dotfiles/fresh/config.json).
# Run after editing keys.json: nu dotfiles/motion/gen-fresh-keymap.nu
# Each motion gets a plain binding and a Shift binding that selects, as keys.json says for Shift.
# Completion keys go to Fresh's popup context. Keys whose action has no Fresh equivalent are reported.

const FRESH_ACTIONS = {
    "char-left": ["move_left", "select_left"],
    "char-right": ["move_right", "select_right"],
    "line-down": ["move_down", "select_down"],
    "line-up": ["move_up", "select_up"],
    "word-backward": ["cnws_word_backward", "select_word_left"],
    "word-forward": ["cnws_word_forward", "select_word_right"],
    "paragraph-backward": ["move_to_paragraph_up", "select_to_paragraph_up"],
    "paragraph-forward": ["move_to_paragraph_down", "select_to_paragraph_down"],
    "line-start": ["move_line_start", "select_line_start"],
    "line-end": ["move_line_end", "select_line_end"],
    "buffer-start": ["move_document_start", "select_document_start"],
    "buffer-end": ["move_document_end", "select_document_end"],
    "quit": ["quit"],
    "remove-word-backward": ["delete_word_backward"],
    "completion-next": ["popup_select_next"],
    "completion-previous": ["popup_select_prev"],
    "completion-accept": ["popup_confirm"],
    "completion-cancel": ["popup_cancel"],
}

def parse-key [spec: string] {
    let parts = ($spec | split row "-")
    {
        key: ($parts | last | str replace -a "<" "" | str replace -a ">" ""),
        modifiers: ($parts | drop 1 | each {|m| match $m { "C" => "ctrl", "M" => "alt", "S" => "shift", _ => $m } })
    }
}

def render-action [keys: list<string>, fresh: list<string>, when: string] {
    $keys | each {|spec|
        let parsed = (parse-key $spec)
        let plain = {key: $parsed.key, modifiers: $parsed.modifiers, action: ($fresh | first), args: {}, when: $when}
        if ($fresh | length) > 1 {
            [$plain, {key: $parsed.key, modifiers: ($parsed.modifiers | append "shift"), action: ($fresh | last), args: {}, when: $when}]
        } else {
            [$plain]
        }
    } | flatten
}

def main [--keys: path, --out: path] {
    let here = $env.FILE_PWD
    let keys_path = if ($keys | is-empty) { $here | path join "keys.json" } else { $keys }
    let out_path = if ($out | is-empty) { $here | path join ".." "fresh" "config.json" | path expand } else { $out }
    let actions = (open $keys_path | get actions)
    let names = ($actions | columns)
    let known = ($FRESH_ACTIONS | columns)
    let mapped = ($names | where {|n| $n in $known })
    let skipped = ($names | where {|n| not ($n in $known) })
    let rows = ($mapped | each {|name|
        let state = ($actions | get $name | columns | first)
        let when = (if $state == "completion" { "popup" } else { "normal" })
        render-action ($actions | get $name | get $state) ($FRESH_ACTIONS | get $name) $when
    } | flatten)
    let config = {active_keybinding_map: "motion", keybinding_maps: {motion: {inherits: "default", bindings: $rows}}}
    mkdir ($out_path | path dirname)
    $config | to json --indent 2 | save -f $out_path
    print $"wrote ($rows | length) bindings to ($out_path)"
    if ($skipped | is-not-empty) { print $"not rendered: ($skipped | str join ', ')" }
}
