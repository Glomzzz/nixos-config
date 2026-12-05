#!/usr/bin/env -S nu --no-config-file
# Pick a clipboard-history entry with fuzzel and copy it back to the clipboard.
# The Nix wrapper puts cliphist, fuzzel and wl-copy on PATH.
def main [] {
    ^cliphist list | ^fuzzel --dmenu --prompt '  ' --width 60 | ^cliphist decode | ^wl-copy
}
