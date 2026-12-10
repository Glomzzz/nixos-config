#!/usr/bin/env -S nu --no-config-file
# Checks for region-click.nu (ryzome decision 0028): the point arithmetic, the focus-ring search, the PPM reader, and
# that click-regions.json's ring color matches niri's focus ring. Prints each case name and a boolean, and exits 1
# when a case fails. Nothing is clicked and no screenshot is taken.
#
#   nu tests/region-click/run.nu

use ../../dotfiles/motion/region-click.nu *

# A 1-row binary PPM from a list of [r g b].
def ppm [pixels: list] {
    let header = ($"P6\n($pixels | length) 1\n255\n" | into binary)
    let body = ($pixels | flatten | each {|c| $c | into binary | bytes at 0..0 } | bytes collect)
    bytes build $header $body
}

def main [] {
    let root = ($env.FILE_PWD | path join ".." ".." | path expand)
    let table = (open --raw ($root | path join "dotfiles" "motion" "click-regions.json") | from json)
    let kdl = (open --raw ($root | path join "dotfiles" "niri" "config.kdl"))
    let niri_color = ($kdl | parse --regex '(?s)focus-ring \{.*?active-color "(?P<c>#[0-9a-fA-F]+)"' | first | get c)

    let ring = [137 180 250]
    let bg = [20 20 20]
    # Two 2-pixel rings around a 5-pixel tile, plus a stray ring-colored pixel inside the tile.
    let row = [$bg $ring $ring $bg $bg $ring $bg $bg $ring $ring $bg]
    let runs = (color-runs $row $ring 24)
    let win = {x: 100.0, y: 40.0, width: 800.0, height: 1000.0}
    let qq = ($table.apps | where name == QQ | first | get regions)

    let cases = [
        [name, ok];
        [left_edge, ((axis-point 100 800 {from: left, offset: 10}) == 110)]
        [right_edge, ((axis-point 100 800 {from: right, offset: 10}) == 890)]
        [top_edge, ((axis-point 40 1000 {from: top, offset: 66}) == 106)]
        [bottom_edge, ((axis-point 40 1000 {from: bottom, offset: 110}) == 930)]
        [center_negative, ((axis-point 40 1000 {from: center, offset: -52}) == 488)]
        [region_point, ((region-point $win {x: {from: left, offset: 260}, y: {from: bottom, offset: 110}}) == {x: 360.0, y: 930.0})]
        # Widening the window moves only the points anchored to the right or the center.
        [fixed_pane_on_resize, ((region-point ($win | upsert width 1600.0) $qq.input) == (region-point $win $qq.input))]
        [hex_rgb, ((hex-rgb "#89b4fa") == $ring)]
        [runs, ($runs == [{first: 1, last: 2}, {first: 5, last: 5}, {first: 8, last: 9}])]
        [runs_tolerance, (((color-runs [[150 190 240]] $ring 24) | length) == 1)]
        [runs_outside_tolerance, ((color-runs [[100 180 250]] $ring 24) | is-empty)]
        [runs_none, ((color-runs [$bg $bg] $ring 24) | is-empty)]
        # The stray pixel is skipped: only the outer rings are the tile size apart.
        [span, ((ring-span $runs 5 0) == {start: 3, size: 5})]
        [span_slack, ((ring-span $runs 6 1) == {start: 3, size: 5})]
        [span_missing, ((ring-span $runs 20 2) == null)]
        [ppm, ((ppm-pixels (ppm [[1 2 3] [137 180 250]])) == [[1 2 3] [137 180 250]])]
        [ring_color_matches_niri, (($table.ring.color | str lowercase) == ($niri_color | str lowercase))]
        [qq_regions, (($qq | columns | sort) == [address content input nav])]
    ]
    for c in $cases { print $"($c.name) ($c.ok)" }
    let failed = ($cases | where ok == false)
    if ($failed | is-not-empty) {
        print -e $"failed: ($failed | get name | str join ', ')"
        exit 1
    }
}
