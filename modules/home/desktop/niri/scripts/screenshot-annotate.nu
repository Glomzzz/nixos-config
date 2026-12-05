#!/usr/bin/env -S nu --no-config-file
# Region select -> annotate -> save and copy. The Nix wrapper puts grim, slurp, satty,
# wl-copy and coreutils on PATH, since niri starts commands with a minimal environment.
def main [] {
    let out = ($env.HOME | path join "Pictures" "Screenshots")
    ^mkdir -p $out
    let stamp = (date now | format date '%Y%m%dT%H%M%S')
    let geometry = (^slurp -d | str trim)
    ^grim -g $geometry -t ppm - | ^satty --filename - --fullscreen --early-exit --copy-command wl-copy --output-filename ($out | path join $"satty-($stamp).png")
}
