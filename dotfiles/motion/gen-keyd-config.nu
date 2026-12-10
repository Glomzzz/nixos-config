#!/usr/bin/env nu
# Writes dotfiles/motion/keyd.conf and keyd-binds.json from keys.json, keyd.json and keyd-apps.json.
#
# keyd.conf is what every unconfigured GUI program gets (ryzome docs/keymap/standard.md, column "keyd sends"):
# - Each standard chord sends its keyd.json translation, or nothing when keyd.json has none.
# - Every other Alt chord is swallowed (decision 0010), and so are the chords in keyd.json's swallow list.
# - M-SPC toggles the selection layer (decisions 0011, 0020): motion chords send their Shift form, and Escape,
#   M-SPC, a deletion chord, typing, or a key with Ctrl leaves it.
# - The navigation layer (decision 0024) is entered only where keyd-apps.json binds C-h to toggle(nav).
# - Composite layers with more modifiers pass their chords through unchanged, so Super chords reach niri and
#   Ctrl+Alt chords reach the program.
# keyd-binds.json holds the runtime bindings motion-focus.nu applies per focused program: the pass-through lines
# for programs with their own configuration (kitty, Emacs), and the per-program tables of keyd-apps.json.
#
# After editing keys.json, keyd.json or keyd-apps.json, run:  nu dotfiles/motion/gen-keyd-config.nu

# The keyd layer that each modifier letter selects, and the order of the letters in a layer name.
const LAYER_OF = {C: "control", A: "alt", S: "shift", M: "meta"}
const NAME_ORDER = ["C", "A", "S", "M"]
# The order of the modifier letters in a keyd key expression (C-A-M-S-x).
const OUTPUT_ORDER = ["C", "A", "M", "S"]

# The base layers that translate or swallow; every other layer here is a composite.
const BASE_LAYERS = [["A"], ["A", "S"], ["C"], ["C", "S"]]
# Composite layers that pass their chords through: each binds every key its smaller layers bind.
const PASS_LAYERS = [["C", "A"], ["A", "M"], ["C", "M"], ["C", "A", "S"], ["A", "S", "M"], ["C", "A", "M"], ["C", "S", "M"], ["C", "A", "S", "M"]]

# keys.json characters typed with Shift, by the key they are on.
const SHIFTED = {"!": "1", "@": "2", "#": "3", "$": "4", "%": "5", "^": "6", "&": "7", "*": "8", "(": "9", ")": "0", "_": "minus", "+": "equal", "{": "leftbrace", "}": "rightbrace", ":": "semicolon", "\"": "apostrophe", "~": "grave", "|": "backslash", "<": "comma", ">": "dot", "?": "slash"}
# keys.json punctuation without Shift, by its keyd name.
const PLAIN = {"-": "minus", "=": "equal", "[": "leftbrace", "]": "rightbrace", ";": "semicolon", "'": "apostrophe", "`": "grave", "\\": "backslash", ",": "comma", ".": "dot", "/": "slash"}
# keys.json <name> keys by their keyd name.
const NAMED = {tab: "tab", enter: "enter", escape: "esc", backspace: "backspace", delete: "delete", left: "left", right: "right", up: "up", down: "down", home: "home", end: "end", prior: "pageup", next: "pagedown"}

# The keys that type text: an Alt chord on any of them is swallowed unless the standard binds it, and typing any
# of them leaves the selection and navigation layers.
def typing-keys [] {
    let letters = ("abcdefghijklmnopqrstuvwxyz" | split chars)
    let digits = ("0123456789" | split chars)
    $letters ++ $digits ++ ["minus", "equal", "leftbrace", "rightbrace", "semicolon", "apostrophe", "grave", "backslash", "comma", "dot", "slash", "space"]
}

# A keys.json chord (M-h, M-H, C-S-<tab>, M-SPC, M-(): its modifier letters (keys.json M- is Alt, letter A) and its
# keyd key. Returns null for a chord keyd cannot see as one key press.
def parse-chord [chord: string] {
    mut rest = $chord
    mut mods = []
    if ($rest | str starts-with "C-") and (($rest | str length) > 2) {
        $mods = ($mods | append "C")
        $rest = ($rest | str substring 2..)
    }
    if ($rest | str starts-with "M-") and (($rest | str length) > 2) {
        $mods = ($mods | append "A")
        $rest = ($rest | str substring 2..)
    }
    if ($rest | str starts-with "S-") and (($rest | str length) > 2) {
        $mods = ($mods | append "S")
        $rest = ($rest | str substring 2..)
    }
    mut key = ""
    if $rest == "SPC" {
        $key = "space"
    } else if ($rest =~ '^<[a-z]+>$') {
        $key = ($NAMED | get -o ($rest | str substring 1..-2) | default "")
    } else if ($rest =~ '^[a-z0-9]$') {
        $key = $rest
    } else if ($rest =~ '^[A-Z]$') {
        $mods = ($mods | append "S")
        $key = ($rest | str lowercase)
    } else if ($rest in $SHIFTED) {
        $mods = ($mods | append "S")
        $key = ($SHIFTED | get $rest)
    } else if ($rest in $PLAIN) {
        $key = ($PLAIN | get $rest)
    }
    if $key == "" { return null }
    {mods: ($mods | uniq), key: $key}
}

# The layer name for modifier letters: control+alt+shift+meta order.
def layer-name [mods: list<string>] {
    $NAME_ORDER | where {|l| $l in $mods } | each {|l| $LAYER_OF | get $l } | str join "+"
}

# The keyd expression for a key with modifier letters, e.g. C-A-h.
def key-expr [mods: list<string>, key: string] {
    ($OUTPUT_ORDER | where {|l| $l in $mods } | each {|l| $l + "-" } | str join) + $key
}

# A keyd.json output as a keyd expression: a key, or a macro for a list.
def out-expr [out: any] {
    if (($out | describe) | str starts-with "list") { "macro(" + ($out | str join " ") + ")" } else { $out }
}

# The expression with Shift added to its key: C-left becomes C-S-left.
def with-shift [expr: string] {
    let p = ($expr | parse --regex '^(?P<mods>(?:[CAMS]-)*)(?P<key>.+)$' | first)
    if ($p.mods | str contains "S-") { $expr } else { $p.mods + "S-" + $p.key }
}

# Same modifier letters, in any order.
def same-mods [a: list<string>, b: list<string>] {
    (($a | sort) == ($b | sort))
}

# The standard's rows for the base layers: {mods, key, out, action}. Later rows replace earlier ones.
def base-rows [actions: record, keyd: record] {
    # Every Alt chord on a typing key is swallowed first (decision 0010); the standard's own chords replace these.
    let swallowed = ([["A"], ["A", "S"]] | each {|mods| typing-keys | each {|k| {mods: $mods, key: $k, out: "noop", action: ""} } } | flatten)
    let standard = ($actions | columns | each {|action|
        let chords = ($actions | get $action | get -o default | default [])
        $chords | each {|chord|
            let c = (parse-chord $chord)
            if $c == null { error make {msg: $"keys.json: keyd cannot bind ($action) chord '($chord)'"} }
            let base = ($BASE_LAYERS | any {|b| same-mods $b $c.mods })
            if not $base {
                []
            } else {
                let own = (key-expr $c.mods $c.key)
                let out = if $action == "select-toggle" {
                    "toggle(select)"
                } else if $action in $keyd.motion {
                    $keyd.motion | get $action
                } else if $action in $keyd.send {
                    out-expr ($keyd.send | get $action)
                } else {
                    "noop"
                }
                # A chord that sends itself needs no binding.
                if $out == $own { [] } else { [{mods: $c.mods, key: $c.key, out: $out, action: $action}] }
            }
        } | flatten
    } | flatten)
    let extra = ($keyd.swallow | each {|chord|
        let c = (parse-chord $chord)
        {mods: $c.mods, key: $c.key, out: "noop", action: ""}
    })
    dedupe ($swallowed ++ $standard ++ $extra)
}

# Keep the last row for each layer and key, in first-seen order.
def dedupe [rows: list] {
    let keyed = ($rows | enumerate | each {|r| $r.item | insert id ((layer-name $r.item.mods) + " " + $r.item.key) | insert n $r.index })
    let last = ($keyed | group-by id | values | each {|g| $g | last })
    let first = ($keyed | group-by id | transpose id g | each {|t| {id: $t.id, n: ($t.g | first | get n)} })
    $last | each {|r| $r | upsert n ($first | where id == $r.id | first | get n) } | sort-by n | reject id n
}

# Pass-through rows: each composite layer of PASS_LAYERS binds every key that its smaller base layers bind to
# itself with all its modifiers.
def pass-rows [rows: list] {
    $PASS_LAYERS | each {|mods|
        $rows | where {|r| $r.mods | all {|m| $m in $mods } } | get key | uniq | each {|k| {mods: $mods, key: $k, out: (key-expr $mods $k), action: ""} }
    } | flatten
}

# The selection layer: Escape leaves it, typing leaves it and types, and inside it the motion chords select.
def select-sections [rows: list, keyd: record] {
    let leave = (["enter", "tab", "backspace", "delete"] ++ (typing-keys) | each {|k| $"($k) = clearm\(($k)\)" })
    let with_alt = ($rows | where {|r| "A" in $r.mods } | each {|r|
        let out = if $r.action in $keyd.motion {
            with-shift $r.out
        } else if ($r.action | str starts-with "delete-") {
            # A deletion chord removes the selection.
            "clearm(delete)"
        } else if $r.action == "select-toggle" {
            "clear()"
        } else {
            $r.out
        }
        {layer: ((layer-name $r.mods) + "+select"), line: $"($r.key) = ($out)"}
    })
    let with_control = ($rows | where {|r| $r.mods == ["C"] and $r.action == "clear" } | each {|r| {layer: "control+select", line: $"($r.key) = clear\(\)"} })
    {
        single: (["", "[select]", "", "esc = clear()"] ++ $leave)
        composite: ($with_alt ++ $with_control)
    }
}

# The navigation layer: Escape leaves it, Enter and typing leave it and reach the program, the region keys leave
# it, and keyd.json's nav table steps through the list.
def nav-sections [keyd: record] {
    let leave = (["enter", "tab"] ++ (typing-keys) | each {|k| $"($k) = clearm\(($k)\)" })
    let keys = ($keyd.nav | columns | each {|chord|
        let c = (parse-chord $chord)
        {layer: ((layer-name $c.mods) + "+nav"), line: $"($c.key) = (out-expr ($keyd.nav | get $chord))"}
    })
    let regions = (["h", "j", "k", "l"] | each {|k| {layer: "control+nav", line: $"($k) = clear\(\)"} })
    {
        single: (["", "[nav]", "", "esc = clear()"] ++ $leave)
        composite: ($regions ++ $keys)
    }
}

# Sections for rows, ordered so each composite follows its parts.
def render-sections [lines: list] {
    let names = ($lines | get layer | uniq | each {|n| {name: $n, parts: ($n | split row "+" | length)} } | sort-by parts | get name)
    $names | each {|n| ["", $"[($n)]", ""] ++ ($lines | where layer == $n | get line) } | flatten
}

def render-conf [rows: list, keyd: record] {
    let base = ($rows | each {|r| {layer: (layer-name $r.mods), line: $"($r.key) = ($r.out)"} })
    let pass = (pass-rows $rows | each {|r| {layer: (layer-name $r.mods), line: $"($r.key) = ($r.out)"} })
    let sel = (select-sections $rows $keyd)
    let nav = (nav-sections $keyd)
    let header = [
        "# Generated by gen-keyd-config.nu from dotfiles/motion/keys.json and keyd.json. Do not edit by hand.",
        "",
        "[ids]",
        "",
        "*",
        "",
        "[main]",
        "",
        "# Caps Lock holds the control layer: Control for every chord. A tap emits nothing.",
        "capslock = layer(control)",
        "# Right Shift is still Shift when held, and a lone tap still sends Shift_R, so input methods that toggle on it keep working.",
        "rightshift = overload(shift, rightshift)",
    ]
    let single = ($base | where {|l| not ($l.layer | str contains "+") })
    let composite = ($base | where {|l| $l.layer | str contains "+" })
    ($header ++ (render-sections $single) ++ $sel.single ++ $nav.single ++ (render-sections ($composite ++ $pass ++ $sel.composite ++ $nav.composite)) ++ [""]) | str join (char nl)
}

# Runtime bind lines for one program's table: chord to keyd output. The optional nav and select tables replace the
# navigation-layer and selection-layer keys while the program has focus.
def app-binds [app: record] {
    let main = ($app.keys | columns | each {|chord|
        let c = (parse-chord $chord)
        if $c == null { error make {msg: $"keyd-apps.json: keyd cannot bind '($chord)'"} }
        $"(layer-name $c.mods).($c.key) = (out-expr ($app.keys | get $chord))"
    })
    let layered = (["nav", "select"] | each {|layer|
        let table = ($app | get -o $layer | default {})
        $table | columns | each {|chord|
            let c = (parse-chord $chord)
            if $c == null or ($c.mods | is-empty) { error make {msg: $"keyd-apps.json: keyd cannot bind ($layer) '($chord)'"} }
            $"(layer-name $c.mods)+($layer).($c.key) = (out-expr ($table | get $chord))"
        }
    } | flatten)
    $main ++ $layered
}

def render-binds [rows: list, apps: record] {
    {
        description: "Generated by gen-keyd-config.nu from keys.json, keyd.json and keyd-apps.json. Do not edit by hand. motion-focus.nu applies passthrough while an exempt program has focus, and an app's binds while it has focus."
        exempt: ($apps.exempt | select name match)
        passthrough: ($rows | each {|r| $"(layer-name $r.mods).($r.key) = (key-expr $r.mods $r.key)" })
        apps: ($apps.apps | each {|a| {name: $a.name, match: $a.match, binds: (app-binds $a)} })
    } | to json --indent 2
}

def main [] {
    let dir = $env.FILE_PWD
    let actions = (open --raw ($dir | path join "keys.json") | from json | get actions)
    let keyd = (open --raw ($dir | path join "keyd.json") | from json)
    let apps = (open --raw ($dir | path join "keyd-apps.json") | from json)
    let rows = (base-rows $actions $keyd)
    let conf_path = ($dir | path join "keyd.conf")
    let binds_path = ($dir | path join "keyd-binds.json")
    render-conf $rows $keyd | save -f --raw $conf_path
    ((render-binds $rows $apps) + (char nl)) | save -f --raw $binds_path
    print ("wrote " + $conf_path + " and " + $binds_path)
}
