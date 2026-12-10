#!/usr/bin/env nu
# Prints one waybar JSON line whenever keyd's toggled layers change: SEL while the selection layer is on, NAV
# while the navigation layer is on, and empty text otherwise (ryzome decisions 0020, 0024). `keyd listen` prints
# +layer and -layer as layers turn on and off, and /layout when the layout changes.

const SHOWN = {select: "SEL", nav: "NAV"}

def emit [active: list<string>] {
    let text = ($active | each {|l| $SHOWN | get $l } | str join " ")
    let tip = if ($text | is-empty) { "" } else { "keyd layer: " + ($active | str join ", ") }
    print ({text: $text, tooltip: $tip, class: ($active | str join " ")} | to json --raw)
}

def main [] {
    mut active = []
    emit $active
    for line in (^keyd listen | lines) {
        let sign = ($line | str substring 0..0)
        let layer = ($line | str substring 1..)
        if not ($layer in $SHOWN) { continue }
        let next = if $sign == "+" { $active | append $layer | uniq } else if $sign == "-" { $active | where {|l| $l != $layer } } else { $active }
        if $next != $active {
            $active = $next
            emit $active
        }
    }
}
