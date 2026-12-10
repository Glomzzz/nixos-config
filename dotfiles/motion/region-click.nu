#!/usr/bin/env nu
# Clicks one region of the focused window, for programs that have no key for it (ryzome decision 0028).
# keyd (keyd-apps.json) turns a region key into a hidden chord while such a program has focus, and niri binds the
# chord to this script with the region's name: nav, address, content or input.
#
# click-regions.json places each region as an offset in logical pixels from an edge (or the center) of the
# window, because these programs keep fixed-size panes when the window grows. niri reports a tiled window's
# size but not its position, so the position comes from the focus ring: one screenshot row and one column through
# the focused output, searched for the ring color at the distance the tile size predicts. The pointer is moved
# to the bottom-right corner of the layout, then by the difference to the point, and clicks there; it stays.
#
# Usage: nu region-click.nu <region> [--dry-run]   (prints the point instead of clicking)
# Test:  nu tests/region-click/run.nu

# One axis of a point: start and size of the window on that axis, and the spec {from, offset}.
# from is left/top (start + offset), right/bottom (end - offset), or center (middle + offset).
export def axis-point [start: number, size: number, spec: record] {
    match $spec.from {
        "left" | "top" => ($start + $spec.offset)
        "right" | "bottom" => ($start + $size - $spec.offset)
        "center" => ($start + $size / 2 + $spec.offset)
        _ => (error make {msg: $"click-regions.json: unknown edge '($spec.from)'"})
    }
}

# The point for a region spec {x, y} in a window rectangle {x, y, width, height}.
export def region-point [win: record, spec: record] {
    {x: (axis-point $win.x $win.width $spec.x), y: (axis-point $win.y $win.height $spec.y)}
}

# "#89b4fa" as [137 180 250].
export def hex-rgb [hex: string] {
    let h = ($hex | str trim --left --char "#")
    [0 2 4] | each {|i| $h | str substring $i..($i + 1) | into int --radix 16 }
}

# Runs of matching pixels in a list of [r g b]: [{first, last}] by pixel index.
export def color-runs [pixels: list, rgb: list, tolerance: int] {
    let hits = ($pixels | enumerate | where {|p|
        (($p.item.0 - $rgb.0 | math abs) <= $tolerance) and (($p.item.1 - $rgb.1 | math abs) <= $tolerance) and (($p.item.2 - $rgb.2 | math abs) <= $tolerance)
    } | get index)
    if ($hits | is-empty) { return [] }
    mut runs = []
    mut first = ($hits | first)
    mut last = $first
    for i in ($hits | skip 1) {
        if $i == $last + 1 {
            $last = $i
        } else {
            $runs = ($runs | append {first: $first, last: $last})
            $first = $i
            $last = $i
        }
    }
    $runs | append {first: $first, last: $last}
}

# The tile between two ring runs whose inner gap matches the tile size: {start, size} in pixels, or null.
# span is the tile size in pixels; slack is the allowed difference.
export def ring-span [runs: list, span: number, slack: number] {
    for a in $runs {
        for b in $runs {
            if $b.first > $a.last {
                let inner = ($b.first - $a.last - 1)
                if (($inner - $span) | math abs) <= $slack {
                    return {start: ($a.last + 1), size: $inner}
                }
            }
        }
    }
    null
}

# The pixels of a binary PPM (P6, maxval 255) as a list of [r g b].
export def ppm-pixels [data: binary] {
    # The header is three newline-terminated fields: magic, size, maxval.
    mut off = 0
    for _ in 1..3 {
        $off = (($data | bytes at $off.. | bytes index-of 0x[0a]) + $off + 1)
    }
    let body = ($data | bytes at $off..)
    let n = (($body | bytes length) / 3 | math floor)
    0..<$n | each {|i| [($body | bytes at ($i * 3)..($i * 3) | into int) ($body | bytes at ($i * 3 + 1)..($i * 3 + 1) | into int) ($body | bytes at ($i * 3 + 2)..($i * 3 + 2) | into int)] }
}

# One screenshot line through the layout, in logical coordinates, as pixels.
def grab [grim: string, x: number, y: number, w: number, h: number] {
    let tmp = (mktemp -t region-click.XXXXXX)
    let geometry = $"($x | math round),($y | math round) ($w | math round)x($h | math round)"
    let r = (^$grim -t ppm -g $geometry $tmp | complete)
    if $r.exit_code != 0 {
        rm -f $tmp
        error make {msg: $"grim failed: ($r.stderr | str trim)"}
    }
    let pixels = (ppm-pixels (open --raw $tmp | into binary))
    rm -f $tmp
    $pixels
}

# The focused window's rectangle in logical layout coordinates, found from its focus ring, or null.
def window-rect [niri: string, grim: string, ring: record, win: record] {
    let out = (^$niri msg --json focused-output | from json)
    let o = $out.logical
    let rgb = (hex-rgb $ring.color)
    let tile = $win.layout.tile_size
    let slack = ($ring.slack * $o.scale)
    let row = (grab $grim $o.x ($o.y + $o.height / 2) $o.width 1)
    let h = (ring-span (color-runs $row $rgb $ring.tolerance) ($tile.0 * $o.scale) $slack)
    if $h == null { return null }
    let left = ($o.x + $h.start / $o.scale)
    let col = (grab $grim ($left + $tile.0 / 2) $o.y 1 $o.height)
    let v = (ring-span (color-runs $col $rgb $ring.tolerance) ($tile.1 * $o.scale) $slack)
    if $v == null { return null }
    let top = ($o.y + $v.start / $o.scale)
    let off = $win.layout.window_offset_in_tile
    {x: ($left + $off.0), y: ($top + $off.1), width: ($win.layout.window_size.0 | into float), height: ($win.layout.window_size.1 | into float)}
}

# Moves the pointer to a point in logical layout coordinates and clicks.
def click-at [niri: string, wlrctl: string, p: record] {
    let outputs = (^$niri msg --json outputs | from json | values | where logical != null | get logical)
    let corner_x = ($outputs | each {|o| $o.x + $o.width } | math max)
    let corner_y = ($outputs | each {|o| $o.y + $o.height } | math max)
    # Relative motion is clamped at the layout's edge, so a large move lands in the bottom-right corner. The
    # top-left corner is avoided: it is niri's hot corner for the overview.
    ^$wlrctl pointer move 100000 100000
    ^$wlrctl pointer move (($p.x - $corner_x) | math round) (($p.y - $corner_y) | math round)
    ^$wlrctl pointer click left
}

def main [
    region: string,  # a region of click-regions.json, e.g. content or input
    --table: string = "",  # click-regions.json; defaults to the one next to this script
    --niri: string = "niri",
    --grim: string = "grim",
    --wlrctl: string = "wlrctl",
    --dry-run  # print the point instead of clicking
] {
    let path = if $table == "" { $env.FILE_PWD | path join "click-regions.json" } else { $table }
    let regions = (open --raw $path | from json)
    let win = (^$niri msg --json focused-window | from json)
    if $win == null { return }
    let app = ($regions.apps | where {|a| ($win.app_id? | default "") =~ $a.match })
    if ($app | is-empty) { return }
    let spec = ($app | first | get regions | get -o $region)
    if $spec == null { error make {msg: $"click-regions.json: no region '($region)' for ($app | first | get name)"} }
    let rect = (window-rect $niri $grim $regions.ring $win)
    if $rect == null {
        print -e "region-click: the focused window's focus ring is not on screen"
        exit 1
    }
    let p = (region-point $rect $spec)
    if $dry_run {
        print ({window: $rect, point: $p} | to nuon)
        return
    }
    click-at $niri $wlrctl $p
}
