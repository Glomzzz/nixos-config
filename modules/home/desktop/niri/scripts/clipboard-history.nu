#!/usr/bin/env -S nu --no-config-file
# Toggle Quickshell's clipboard-history popup when running, otherwise pick an entry with fuzzel and copy it back.
# The Nix wrapper puts quickshell (qs), cliphist, fuzzel and wl-copy on PATH.
def main [] {
    let config = ($env.HOME | path join ".config/quickshell/shell.qml")
    let ipc = (^qs -p $config ipc call clipboard toggle | complete)
    if $ipc.exit_code == 0 { return }
    ^cliphist list | ^fuzzel --dmenu --prompt '  ' --width 60 | ^cliphist decode | ^wl-copy
}
