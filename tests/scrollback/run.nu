#!/usr/bin/env -S nu --no-config-file
# Checks for the scrollback viewer's keys and motions (dotfiles/nushell/scrollback.nu). Prints each case name and a
# boolean, and exits 1 when a case fails. Values come from a child nu started with -c, which loads the viewer without
# running its main.
#
#   nu tests/scrollback/run.nu

def main [] {
    let root = ($env.FILE_PWD | path join ".." ".." | path expand)
    let viewer = ($root | path join "dotfiles" "nushell" "scrollback.nu")
    let keys = ($root | path join "dotfiles" "motion" "keys.json")
    let actions = ('(open --raw "' + $keys + '" | from json | get actions)')
    let para = '[a, "", b, c, "", d]'
    let prelude = 'def st0 [line: int, col: int] { return {line: $line, col: $col, sel: false, layer: false, al: 0, ac: 0, top: 0, left: 0, quit: false, msg: "", word_cache: []} }; def tbl [] { motion-table ' + $actions + ' }; def k [code: string, ...mods: string] { {type: key, code: $code, modifiers: ($mods | each {|m| "keymodifiers(" + $m + ")" })} }; '
    let expr = '{
  notation_ctrl: (notation "h" true false false),
  notation_ctrl_alt: (notation "h" true true false),
  notation_ctrl_shift: (notation "q" true false true),
  notation_alt: (notation "h" false true false),
  notation_alt_upper: (notation "H" false true true),
  notation_alt_space: (notation " " false true false),
  table_alt_upper_i: (tbl | where key == "M-I" | first | get name),
  table_alt_space: (tbl | where key == "M-SPC" | first | get name),
  table_clear: (tbl | where key == "C-g" | first | get name),
  table_ctrl_j: (tbl | where key == "C-j" | first | get name),
  para_fwd_0: (paragraph-target "forward" ' + $para + ' 0),
  para_fwd_1: (paragraph-target "forward" ' + $para + ' 1),
  para_fwd_4: (paragraph-target "forward" ' + $para + ' 4),
  para_back_5: (paragraph-target "backward" ' + $para + ' 5),
  para_back_4: (paragraph-target "backward" ' + $para + ' 4),
  para_back_1: (paragraph-target "backward" ' + $para + ' 1),
  char_left_wrap: (action-target {line: 1, col: 0} "char-left" ["ab", "cd"] 5),
  char_right_wrap: (action-target {line: 0, col: 2} "char-right" ["ab", "cd"] 5),
  word_forward: (action-target {line: 0, col: 0} "word-forward" ["ab cd"] 5),
  line_end: (action-target {line: 0, col: 0} "line-end" ["ab"] 5),
  indent_start: (action-target {line: 0, col: 5} "line-indent-start" ["  ab  "] 5),
  code_end: (action-target {line: 0, col: 0} "line-code-end" ["  ab  "] 5),
  page_down: (action-target {line: 0, col: 0} "page-down" ["a", "b", "c"] 2),
  buffer_end: (action-target {line: 0, col: 0} "buffer-end" ["ab", "cd"] 5),
  key_alt_upper_y: (handle (st0 0 2) (k "Y" alt shift) ["ab cd"] ["ab cd"] 5 (tbl) | select line col sel quit),
  key_alt_upper_h_no_select: (handle (st0 0 5) (k "H" alt shift) ["  ab cd"] ["  ab cd"] 7 (tbl) | select line col sel quit),
  key_layer_on: (handle (st0 0 2) (k " " alt) ["ab cd"] ["ab cd"] 5 (tbl) | select line col sel layer al ac),
  key_layer_extends: (handle ((st0 0 2) | upsert sel true | upsert layer true | upsert ac 2) (k "l" alt) ["ab cd"] ["ab cd"] 5 (tbl) | select line col sel layer al ac),
  key_layer_off: (handle ((st0 0 2) | upsert sel true | upsert layer true) (k " " alt) ["ab cd"] ["ab cd"] 5 (tbl) | select sel layer),
  key_select_line: (handle (st0 0 2) (k "6" alt) ["ab cd", "x"] ["ab cd", "x"] 5 (tbl) | select line col sel layer al ac),
  key_select_paragraph: (handle (st0 2 0) (k "7" alt) ' + $para + ' ' + $para + ' 5 (tbl) | select line col sel layer al ac),
  key_ctrl_g_clears: (handle ((st0 0 2) | upsert sel true | upsert layer true) (k "g" control) ["ab cd"] ["ab cd"] 5 (tbl) | select line col sel layer quit),
  key_alt_h_wraps: (handle (st0 1 0) (k "h" alt) ["ab cd", "xy"] ["ab cd", "xy"] 5 (tbl) | select line col sel quit),
  key_q_quits: (handle (st0 0 0) (k "q") ["ab"] ["ab"] 5 (tbl) | select quit),
  key_ctrl_q_quits: (handle (st0 0 0) (k "q" control) ["ab"] ["ab"] 5 (tbl) | select quit),
  key_ctrl_j_quits: (handle (st0 0 0) (k "j" control) ["ab"] ["ab"] 5 (tbl) | select quit),
  key_shift_left_selects: (handle (st0 0 2) (k "left" shift) ["ab cd"] ["ab cd"] 5 (tbl) | select line col sel quit),
  key_left_arrow: (handle (st0 0 2) (k "left") ["ab cd"] ["ab cd"] 5 (tbl) | select line col sel quit)
} | to json'
    let script = ('source ' + ($viewer | into string) + '; ' + $prelude + $expr)
    let got = (^nu --no-config-file -c $script | from json)
    let want = {
        notation_ctrl: "C-h",
        notation_ctrl_alt: "C-M-h",
        notation_ctrl_shift: "C-S-q",
        notation_alt: "M-h",
        notation_alt_upper: "M-H",
        notation_alt_space: "M-SPC",
        table_alt_upper_i: "buffer-start",
        table_alt_space: "select-toggle",
        table_clear: "clear",
        table_ctrl_j: "region-input",
        para_fwd_0: {line: 1, col: 0},
        para_fwd_1: {line: 4, col: 0},
        para_fwd_4: {line: 5, col: 1},
        para_back_5: {line: 4, col: 0},
        para_back_4: {line: 1, col: 0},
        para_back_1: {line: 0, col: 0},
        char_left_wrap: {line: 0, col: 2},
        char_right_wrap: {line: 1, col: 0},
        word_forward: {line: 0, col: 3},
        line_end: {line: 0, col: 2},
        indent_start: {line: 0, col: 2},
        code_end: {line: 0, col: 4},
        page_down: {line: 2, col: 0},
        buffer_end: {line: 1, col: 2},
        key_alt_upper_y: {line: 0, col: 0, sel: false, quit: false},
        key_alt_upper_h_no_select: {line: 0, col: 2, sel: false, quit: false},
        key_layer_on: {line: 0, col: 2, sel: true, layer: true, al: 0, ac: 2},
        key_layer_extends: {line: 0, col: 3, sel: true, layer: true, al: 0, ac: 2},
        key_layer_off: {sel: false, layer: false},
        key_select_line: {line: 0, col: 5, sel: true, layer: true, al: 0, ac: 0},
        key_select_paragraph: {line: 3, col: 1, sel: true, layer: true, al: 2, ac: 0},
        key_ctrl_g_clears: {line: 0, col: 2, sel: false, layer: false, quit: false},
        key_alt_h_wraps: {line: 0, col: 5, sel: false, quit: false},
        key_q_quits: {quit: true},
        key_ctrl_q_quits: {quit: true},
        key_ctrl_j_quits: {quit: true},
        key_shift_left_selects: {line: 0, col: 1, sel: true, quit: false},
        key_left_arrow: {line: 0, col: 1, sel: false, quit: false},
    }
    let results = ($want | columns | each {|name|
        {name: $name, ok: (($got | get $name) == ($want | get $name))}
    })
    for r in $results { print ($r.name + " " + ($r.ok | into string)) }
    if ($results | where ok == false | is-not-empty) { exit 1 }
}
