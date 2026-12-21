#!/usr/bin/env -S nu --no-config-file
# Run with nu --no-config-file tests/zellij/run.nu. Only the direct map may intercept application keys.
use std/assert

def main [] {
    let dotfiles = ($env.FILE_PWD | path join ../../dotfiles)
    let actions = (open ($dotfiles | path join motion keys.json) | get actions)
    let config = (open --raw ($dotfiles | path join zellij config.kdl) | from kdl --spec 1)
    let keys = ($config | where name == keybinds | first)
    assert $keys.props.clear-defaults
    assert equal ($config | where name == default_mode | first | get args) [locked]
    assert equal ($config | where name == support_kitty_keyboard_protocol | first | get args) [true]

    # An additional shared or typing-mode block could silently take keys away from the pane.
    let direct = ($keys.children | where name in [shared shared_except shared_among locked normal])
    assert equal ($direct | get name) [shared_among]
    assert equal $direct.0.args [locked normal]
    let actual = ($direct.0.children | each {|binding|
        assert equal $binding.name bind
        assert equal ($binding.children | length) 1
        let command = $binding.children.0
        [$binding.args ([$command.name ...$command.args] | str join ' ')]
    })

    let standard = {
        pane-left: 'MoveFocus Left', pane-down: 'MoveFocus Down'
        pane-up: 'MoveFocus Up', pane-right: 'MoveFocus Right'
        pane-next: FocusNextPane, pane-previous: FocusPreviousPane
        pane-only: ToggleFocusFullscreen, split-below: 'NewPane Down', split-right: 'NewPane Right'
        tab-next: GoToNextTab, tab-previous: GoToPreviousTab
    }
    let numbered = (1..9 | each {|n| {name: $"tab-select-($n)", command: $"GoToTab ($n)"} })
    let expected = ($standard | transpose name command | append $numbered | each {|item|
        let chord = ($actions | get $item.name | get default.0)
        let key = ($chord | str replace 'C-' 'Ctrl ' | str replace 'M-' 'Alt ' | str replace 'S-' 'Shift '
            | str replace '<tab>' 'Tab' | str replace 'Alt S' 'Alt Shift s')
        let aliases = if $key == 'Alt $' { [$key 'Alt Shift 4'] } else { [$key] }
        [$aliases $item.command]
    })
    # Ctrl+T stays with Pi and Alt+2 cannot close a pane. No other direct bindings are allowed.
    let allowed = ($expected | append [[['Ctrl b'] 'SwitchToMode Tmux'] [['Ctrl Alt t'] NewTab]])
    assert equal ($actual | sort) ($allowed | sort)
}
