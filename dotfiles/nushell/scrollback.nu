# Scrollback viewer. kitty opens it as an overlay (dotfiles/kitty/kitty.conf, Ctrl+L at the nushell prompt: the
# content region key of ryzome decision 0024) and passes the screen and scrollback on stdin, with colour formatting
# (--stdin-add-formatting).
#
# Keys come from dotfiles/motion/keys.json (state default), the file the other prompts read, so they follow the
# ryzome motion-key standard: M-h/M-l and M-H/M-L move by character and word and wrap across lines (from the start
# of a line M-h goes to the end of the line above); M-k/M-j by line and M-K/M-J by paragraph; M-i/M-u by page and
# M-I/M-U to the start and end of the text; M-y/M-o to the first non-blank and the last non-blank character, and
# M-Y/M-O to the true line start and end. Arrow keys stay within the line, and Shift on an arrow selects.
# M-SPC toggles the selection layer (decision 0020): while it is on, every motion extends the selection. M-6, M-7
# and C-a select the line, the paragraph and everything. Esc or C-g leaves the layer and clears the selection.
# C-c or y copies the selection with wl-copy. A left drag selects, the wheel scrolls; q, C-q (close) and C-j (back
# to the input region) quit. Lines longer than the screen scroll sideways with the cursor.
#
# A line is a list of code points. Motion and selection index code points. Chinese word stops come from a private,
# per-viewer broker. If the helper is not ready or times out, the key uses the existing whitespace rule. The screen
# column of each code point comes from cp-width, so wide characters take two columns. Colour escape sequences are parsed into
# per-code-point attributes and drawn again; no escape text reaches the motions or the copy. Drawn rows are
# cached and only rows whose content changed are drawn again, so a keypress costs a few rows, not the screen.

# Code point ranges, approximating wcwidth. Zero width: combining marks and joiners.
const ZERO_WIDTH = [
    {lo: "\u{0300}", hi: "\u{036f}"}
    {lo: "\u{0483}", hi: "\u{0489}"}
    {lo: "\u{0591}", hi: "\u{05bd}"}
    {lo: "\u{200b}", hi: "\u{200f}"}
    {lo: "\u{20d0}", hi: "\u{20ff}"}
    {lo: "\u{fe00}", hi: "\u{fe0f}"}
    {lo: "\u{fe20}", hi: "\u{fe2f}"}
    {lo: "\u{1ab0}", hi: "\u{1aff}"}
    {lo: "\u{1dc0}", hi: "\u{1dff}"}
    {lo: "\u{e0100}", hi: "\u{e01ef}"}
]

# Wide: East Asian wide and fullwidth characters, and emoji.
const WIDE = [
    {lo: "\u{1100}", hi: "\u{115f}"}
    {lo: "\u{2e80}", hi: "\u{303e}"}
    {lo: "\u{3041}", hi: "\u{33ff}"}
    {lo: "\u{3400}", hi: "\u{4dbf}"}
    {lo: "\u{4e00}", hi: "\u{9fff}"}
    {lo: "\u{a000}", hi: "\u{a4cf}"}
    {lo: "\u{ac00}", hi: "\u{d7a3}"}
    {lo: "\u{f900}", hi: "\u{faff}"}
    {lo: "\u{fe30}", hi: "\u{fe4f}"}
    {lo: "\u{ff00}", hi: "\u{ff60}"}
    {lo: "\u{ffe0}", hi: "\u{ffe6}"}
    {lo: "\u{1f300}", hi: "\u{1f64f}"}
    {lo: "\u{1f680}", hi: "\u{1f6ff}"}
    {lo: "\u{1f900}", hi: "\u{1f9ff}"}
    {lo: "\u{20000}", hi: "\u{3fffd}"}
]

def in-ranges [ch: string, ranges: list] {
    $ranges | any {|r| $ch >= $r.lo and $ch <= $r.hi }
}

# Terminal columns taken by one code point: 0, 1 or 2. Kitty's own tables decide the final layout.
def cp-width [ch: string] {
    if $ch < "\u{0300}" {
        1
    } else if (in-ranges $ch $ZERO_WIDTH) {
        0
    } else if (in-ranges $ch $WIDE) {
        2
    } else {
        1
    }
}

def spaces [n: int] {
    if $n <= 0 { "" } else { 1..$n | each {|_| " " } | str join }
}

def clamp [v: int, lo: int, hi: int] {
    if $v < $lo { $lo } else if $v > $hi { $hi } else { $v }
}

# Attributes in effect. fg and bg hold SGR parameter text ("31", "38;5;208", "38;2;r;g;b") or "" for default.
def default-attrs [] {
    {fg: "", bg: "", b: false, d: false, i: false, u: false, k: false, r: false, h: false, x: false}
}

# The SGR sequence that sets exactly these attributes.
def style-sgr [a: record] {
    mut codes = ["0"]
    if $a.b { $codes = ($codes ++ ["1"]) }
    if $a.d { $codes = ($codes ++ ["2"]) }
    if $a.i { $codes = ($codes ++ ["3"]) }
    if $a.u { $codes = ($codes ++ ["4"]) }
    if $a.k { $codes = ($codes ++ ["5"]) }
    if $a.r { $codes = ($codes ++ ["7"]) }
    if $a.h { $codes = ($codes ++ ["8"]) }
    if $a.x { $codes = ($codes ++ ["9"]) }
    if $a.fg != "" { $codes = ($codes ++ [$a.fg]) }
    if $a.bg != "" { $codes = ($codes ++ [$a.bg]) }
    "\u{1b}[" + ($codes | str join ";") + "m"
}

# Applies one SGR parameter string ("1;38:5:208", "4:3", "") to the attributes.
def apply-sgr [a: record, params: string] {
    let codes = if ($params | is-empty) { [""] } else { $params | split row ";" }
    mut cur = $a
    mut i = 0
    while $i < ($codes | length) {
        let parts = ($codes | get $i | split row ":")
        let head = ($parts | first)
        let n = if ($head =~ '^[0-9]+$') { $head | into int } else { -1 }
        if $n == 38 or $n == 48 or $n == 58 {
            # Colour: colon form (38:5:n, 38:2::r:g:b) or semicolon form (38;5;n, 38;2;r;g;b).
            mut kind = ""
            mut vals = []
            mut skip = 0
            if ($parts | length) > 1 {
                $kind = ($parts | get 1)
                $vals = (if $kind == "2" { $parts | last 3 } else { $parts | skip 2 })
            } else {
                $kind = ($codes | get -o ($i + 1) | default "")
                let count = (if $kind == "2" { 3 } else if $kind == "5" { 1 } else { 0 })
                $vals = ($codes | skip ($i + 2) | take $count)
                $skip = (1 + $count)
            }
            $i = $i + $skip
            let valid = (($kind == "5") and (($vals | length) == 1)) or (($kind == "2") and (($vals | length) == 3))
            if $valid and $n != 58 {
                let code = if $kind == "5" {
                    let idx = ($vals | first)
                    $"($n);5;($idx)"
                } else {
                    let rgb = ($vals | str join ";")
                    $"($n);2;($rgb)"
                }
                if $n == 38 { $cur = ($cur | upsert fg $code) } else { $cur = ($cur | upsert bg $code) }
            }
        } else if $head == "" or $n == 0 {
            $cur = (default-attrs)
        } else if $n == 1 {
            $cur = ($cur | upsert b true)
        } else if $n == 2 {
            $cur = ($cur | upsert d true)
        } else if $n == 3 {
            $cur = ($cur | upsert i true)
        } else if $n == 4 {
            let sub = ($parts | get -o 1 | default "1")
            $cur = ($cur | upsert u ($sub != "0"))
        } else if $n == 5 {
            $cur = ($cur | upsert k true)
        } else if $n == 7 {
            $cur = ($cur | upsert r true)
        } else if $n == 8 {
            $cur = ($cur | upsert h true)
        } else if $n == 9 {
            $cur = ($cur | upsert x true)
        } else if $n == 21 {
            $cur = ($cur | upsert u true)
        } else if $n == 22 {
            $cur = ($cur | upsert b false | upsert d false)
        } else if $n == 23 {
            $cur = ($cur | upsert i false)
        } else if $n == 24 {
            $cur = ($cur | upsert u false)
        } else if $n == 25 {
            $cur = ($cur | upsert k false)
        } else if $n == 27 {
            $cur = ($cur | upsert r false)
        } else if $n == 28 {
            $cur = ($cur | upsert h false)
        } else if $n == 29 {
            $cur = ($cur | upsert x false)
        } else if ($n >= 30 and $n <= 37) or ($n >= 90 and $n <= 97) {
            $cur = ($cur | upsert fg $head)
        } else if $n == 39 {
            $cur = ($cur | upsert fg "")
        } else if ($n >= 40 and $n <= 47) or ($n >= 100 and $n <= 107) {
            $cur = ($cur | upsert bg $head)
        } else if $n == 49 {
            $cur = ($cur | upsert bg "")
        }
        $i = $i + 1
    }
    $cur
}

# Removes escape sequences other than colour (titles, hyperlinks, cursor moves) and control characters, and
# marks each colour (SGR) sequence as "\u{1}params\u{1}". Text between marks keeps the style of its marks.
def mark-sgr [raw: string] {
    $raw
    | str replace -a -r '\x1b\][^\x07\x1b]*(\x07|\x1b\\)' ''
    | str replace -a -r '\x1b\[[0-?]*[ -/]*[@-ln-~]' ''
    | str replace -a -r '\x1b\[([0-9:;]*)m' "\u{1}$1\u{1}"
    | str replace -a -r '\x1b[ -/]*[0-Z\\^-~]' ''
    | str replace -a -r '[\x00\x02-\x08\x0b-\x1f\x7f]' ''
}

def plain-of [marked: string] {
    $marked | str replace -a -r '\x01[^\x01]*\x01' ''
}

# One cell per code point of a marked line: {t: character, w: columns, a: attributes, s: SGR of a}.
# Printable ASCII segments take the fast path (one column each); other segments are walked one code point at a
# time, because tabs, emoji selectors and joiners depend on their neighbours.
def line-cells [marked: string] {
    mut parts = []
    mut a = (default-attrs)
    mut sgr = (style-sgr $a)
    mut col = 0
    mut joined = false
    for p in ($marked | split row "\u{1}" | enumerate) {
        if ($p.index mod 2) == 1 {
            $a = (apply-sgr $a $p.item)
            $sgr = (style-sgr $a)
        } else if ($p.item | is-not-empty) {
            if (not $joined) and ($p.item =~ '^[\x20-\x7e]+$') {
                let chars = ($p.item | split chars)
                let fa = $a
                let fs = $sgr
                $parts = ($parts | append [($chars | each {|ch| {t: $ch, w: 1, a: $fa, s: $fs} })])
                $col = $col + ($chars | length)
            } else {
                mut seg = []
                for ch in ($p.item | split chars) {
                    if $ch == "\t" {
                        let w = (8 - ($col mod 8))
                        $seg = ($seg | append {t: $ch, w: $w, a: $a, s: $sgr})
                        $col = $col + $w
                        $joined = false
                    } else if $ch == "\u{fe0f}" and (not ($seg | is-empty)) and (($seg | last | get w) == 1) {
                        # Emoji presentation selector: the character before it is drawn two columns wide.
                        let prev = ($seg | last)
                        $seg = (($seg | drop 1) | append ($prev | upsert w 2) | append {t: $ch, w: 0, a: $a, s: $sgr})
                        $col = $col + 1
                        $joined = false
                    } else {
                        let w = if $joined { 0 } else { (cp-width $ch) }
                        $joined = ($ch == "\u{200d}")
                        $seg = ($seg | append {t: $ch, w: $w, a: $a, s: $sgr})
                        $col = $col + $w
                    }
                }
                $parts = ($parts | append [$seg])
            }
        }
    }
    $parts | flatten
}

# Index of the cell under display column dcol; the cell count when dcol is past the end.
def index-at [cells: list, dcol: int] {
    mut col = 0
    mut idx = 0
    for c in $cells {
        if $dcol < ($col + $c.w) { return $idx }
        $col = $col + $c.w
        $idx = $idx + 1
    }
    $idx
}

# Display column where cell idx starts.
def cols-before [cells: list, idx: int] {
    mut total = 0
    mut j = 0
    for c in $cells {
        if $j >= $idx { break }
        $total = $total + $c.w
        $j = $j + 1
    }
    $total
}

def follow-cursor [st: record, cells: list, cols: int] {
    let at = (cols-before $cells $st.col)
    let w = (if $st.col < ($cells | length) { [($cells | get $st.col | get w), 1] | math max } else { 1 })
    mut left = $st.left
    if $at < $left { $left = $at }
    if ($at + $w) > ($left + $cols) { $left = ($at + $w - $cols) }
    $st | upsert left $left
}

def sel-range [st: record] {
    if not $st.sel { return null }
    let a = {line: $st.al, col: $st.ac}
    let cur = {line: $st.line, col: $st.col}
    if (($a.line == $cur.line) and ($a.col == $cur.col)) { return null }
    let before = (($a.line < $cur.line) or (($a.line == $cur.line) and ($a.col < $cur.col)))
    if $before { {s: $a, e: $cur} } else { {s: $cur, e: $a} }
}

# First and last line the selection touches; lo -1 and hi -2 when there is none.
def sel-lines [st: record] {
    let sel = (sel-range $st)
    if $sel == null { {lo: -1, hi: -2} } else { {lo: $sel.s.line, hi: $sel.e.line} }
}

def selection-text [st: record, plain: list<string>] {
    let sel = (sel-range $st)
    if $sel == null { return "" }
    let s = $sel.s
    let e = $sel.e
    if $s.line == $e.line {
        $plain | get $s.line | split chars | skip $s.col | take ($e.col - $s.col) | str join
    } else {
        let first = ($plain | get $s.line | split chars | skip $s.col | str join)
        let middle = ($plain | skip ($s.line + 1) | take ($e.line - $s.line - 1))
        let last = ($plain | get $e.line | split chars | take $e.col | str join)
        ([$first] ++ $middle ++ [$last] | str join (char nl))
    }
}

def in-sel [sel, li: int, j: int] {
    if $sel == null {
        false
    } else {
        let after_start = (($li > $sel.s.line) or (($li == $sel.s.line) and ($j >= $sel.s.col)))
        let before_end = (($li < $sel.e.line) or (($li == $sel.e.line) and ($j < $sel.e.col)))
        $after_start and $before_end
    }
}

# Draws one line in the window that starts at display column left. cur is the cursor's cell index, or -1.
def render-row [cells: list, li: int, cur: int, sel, left: int, cols: int] {
    mut out = ""
    mut col = 0
    mut prev_sgr = ""
    for it in ($cells | enumerate) {
        let j = $it.index
        let c = $it.item
        let start = $col
        let end = ($col + $c.w)
        $col = $end
        if $end <= $left { continue }
        if $start >= ($left + $cols) { break }
        let from = ([$start $left] | math max)
        let to = ([$end ($left + $cols)] | math min)
        let on = ((in-sel $sel $li $j) or ($j == $cur))
        let sgr = (if $on { style-sgr ($c.a | upsert r (not $c.a.r)) } else { $c.s })
        if $sgr != $prev_sgr {
            $out = $out + $sgr
            $prev_sgr = $sgr
        }
        if ($c.t == "\t") or (($to - $from) != $c.w) {
            $out = $out + (spaces ($to - $from))
        } else {
            $out = $out + $c.t
        }
    }
    let n = ($cells | length)
    if $cur >= $n and $col >= $left and $col < ($left + $cols) {
        $out = $out + (style-sgr ((default-attrs) | upsert r true)) + " "
    }
    "\u{1b}[2K" + $out + "\u{1b}[0m"
}

# The whole frame from its body rows (one string per screen row above the status row) and the status row.
def frame [st: record, marked: list<string>, size: record, body: list<string>] {
    let w = $size.columns
    let total = ($marked | length)
    let layer = if $st.layer { "SEL  " } else { "" }
    let status = $"($layer)Line ($st.line + 1)/($total)  ($st.msg)  |  q/C-j quit  M-SPC select  C-c copy  C-g clear  wheel scroll"
    let bar = (($status + (spaces $w)) | str substring 0..($w - 1))
    "\u{1b}[H" + ($body | str join "\r\n") + "\r\n\u{1b}[2K\u{1b}[7m" + $bar + "\u{1b}[0m"
}

# The drawn text of line li from the last frame, or null when it was not drawn.
def cached-row [cache: list, li: int] {
    let found = ($cache | where k == $li)
    if ($found | is-empty) { null } else { ($found | first).s }
}

# Whether line li must be drawn again: the cursor or selection was on it before or is on it now.
def row-dirty [li: int, st: record, drawn: record, sl: record] {
    ($li == $st.line) or ($li == $drawn.cur) or (($li >= $sl.lo) and ($li <= $sl.hi)) or (($li >= $drawn.lo) and ($li <= $drawn.hi))
}

def max-top [plain: list<string>, height: int] {
    [(($plain | length) - $height), 0] | math max
}

# Keeps the cursor line inside the visible rows.
def fit-top [st: record, height: int] {
    if $st.line < $st.top {
        $st | upsert top $st.line
    } else if $st.line >= ($st.top + $height) {
        $st | upsert top ($st.line - $height + 1)
    } else {
        $st
    }
}

# Moves the cursor. extend keeps the selection anchor (set on the first extend); otherwise the selection ends.
# Fields keep one type each (sel is a bool, al and ac are ints): nushell types a record field from its first value.
def move-to [st: record, line: int, col: int, extend: bool, plain: list<string>, height: int] {
    let s0 = if $extend and (not $st.sel) {
        $st | upsert sel true | upsert al $st.line | upsert ac $st.col
    } else if $extend {
        $st
    } else {
        $st | upsert sel false
    }
    let l = (clamp $line 0 (($plain | length) - 1))
    let len = (($plain | get $l) | split chars | length)
    let c = (clamp $col 0 $len)
    fit-top ($s0 | upsert line $l | upsert col $c) $height
}

def word-left [chars: list<string>, col: int, cuts: list<int>] {
    mut i = $col
    while $i > 0 and (($chars | get ($i - 1)) =~ '\s') { $i = $i - 1 }
    if $i > 0 {
        $i = $i - 1
        while $i > 0 and not ($i in $cuts) and (($chars | get ($i - 1)) !~ '\s') { $i = $i - 1 }
    }
    $i
}

def word-right [chars: list<string>, col: int, cuts: list<int>] {
    let n = ($chars | length)
    mut i = $col
    if $i < $n and (($chars | get $i) !~ '\s') {
        $i = $i + 1
        while $i < $n and not ($i in $cuts) and (($chars | get $i) !~ '\s') { $i = $i + 1 }
    }
    while $i < $n and (($chars | get $i) =~ '\s') { $i = $i + 1 }
    $i
}

# Convert UTF-8 offsets to this viewer's split-chars columns. The broker
# excludes cuts inside graphemes. Reject malformed offsets without rounding.
def word-columns [text: string, offsets: list<int>] {
    if ($offsets | is-empty) { return [] }
    mut bytes = 0
    mut column = 0
    mut next = 0
    mut cuts = []
    for cluster in ($text | split chars --grapheme-clusters) {
        if $next >= ($offsets | length) { break }
        let wanted = ($offsets | get $next)
        if $wanted < $bytes or $wanted <= 0 { return null }
        if $wanted == $bytes {
            $cuts = ($cuts | append $column)
            $next = $next + 1
        }
        $bytes = $bytes + ($cluster | str length --utf-8-bytes)
        $column = $column + ($cluster | str length --chars)
    }
    if $next == ($offsets | length) { $cuts } else { null }
}

# The viewer's rows are immutable. Keep up to 64 rows of positions only;
# failed replies are not cached, so a cold helper can recover.
def word-cuts [st: record, text: string] {
    let cache = ($st | get -o word_cache | default [])
    let hit = ($cache | where row == $st.line | first 1)
    if ($hit | is-not-empty) { return {cuts: $hit.0.cuts, cache: $cache} }
    if (($env.MOTION_WORD_SOCKET? | default "") == "") or not ($text =~ '\p{Unified_Ideograph}') {
        return {cuts: [], cache: $cache}
    }
    if ($text | encode utf-8 | bytes length) > 4096 { return {cuts: [], cache: $cache} }
    let cuts = (try {
        let reply = ($text | ^scrollback-word-broker cuts | complete)
        if $reply.exit_code == 0 { word-columns $text ($reply.stdout | from json) } else { null }
    } catch { null })
    if $cuts == null { return {cuts: [], cache: $cache} }
    {cuts: $cuts, cache: ($cache | append {row: $st.line, cuts: $cuts} | last 64)}
}

# The viewer's keys: one row per key in keys.json (state default), with its action. Shift is part of the key
# (M-H is line-indent-start); selection is the layer that select-toggle turns on.
def motion-table [actions: record] {
    $actions | columns | each {|action|
        let keys = ($actions | get $action | get -o default | default [])
        $keys | each {|key| {key: $key, name: $action} }
    } | flatten
}

# The keys.json notation for a key event: C-h, C-S-h, C-M-h, C-M-S-h, M-h, and M-H (Alt with Shift on a letter).
def notation [code: string, ctrl: bool, alt: bool, shift: bool] {
    let letter = ($code =~ '^[A-Za-z]$')
    let upper = ($code =~ '^[A-Z]$')
    let base = if $letter { $code | str lowercase } else if ($code == " " or $code == "space") { "SPC" } else { $code }
    let sh = ($shift or $upper)
    if $ctrl and $alt {
        "C-M-" + (if $sh { "S-" } else { "" }) + $base
    } else if $ctrl {
        "C-" + (if $sh { "S-" } else { "" }) + $base
    } else if $alt {
        "M-" + (if ($sh and $letter) { $code | str uppercase } else { $base })
    } else {
        $code
    }
}

# Paragraph motion over the viewer's lines, with the prompt's rule (dotfiles/nushell/motion.nu): a paragraph ends at
# a blank line. Forward goes to the next blank line after the cursor line, or to the end of the text; backward goes
# to the previous blank line, or to the start.
def paragraph-target [direction: string, plain: list<string>, line: int] {
    let last = (($plain | length) - 1)
    if $direction == "forward" {
        mut i = $line + 1
        while ($i <= $last) and (($plain | get $i) != "") { $i = $i + 1 }
        if $i > $last {
            {line: $last, col: (($plain | get $last) | split chars | length)}
        } else {
            {line: $i, col: 0}
        }
    } else {
        mut i = $line - 1
        while ($i >= 0) and (($plain | get $i) != "") { $i = $i - 1 }
        if $i < 0 {
            {line: 0, col: 0}
        } else {
            {line: $i, col: 0}
        }
    }
}

# The cursor target of a motion action, as {line, col}, or null when the action does not move the cursor here.
# Character and word motions wrap across lines; arrow keys (key-target) do not.
def action-target [st: record, action: string, plain: list<string>, page: int, cuts: list<int> = []] {
    let chars = ($plain | get $st.line | split chars)
    let len = ($chars | length)
    let last_line = (($plain | length) - 1)
    let end_of_line_above = if $st.line > 0 {
        let up = ($st.line - 1)
        {line: $up, col: (($plain | get $up) | split chars | length)}
    } else {
        {line: $st.line, col: 0}
    }
    let start_of_line_below = if $st.line < $last_line {
        {line: ($st.line + 1), col: 0}
    } else {
        {line: $st.line, col: $len}
    }
    if $action == "char-left" {
        if $st.col > 0 { {line: $st.line, col: ($st.col - 1)} } else { $end_of_line_above }
    } else if $action == "char-right" {
        if $st.col < $len { {line: $st.line, col: ($st.col + 1)} } else { $start_of_line_below }
    } else if $action == "word-backward" {
        if $st.col > 0 { {line: $st.line, col: (word-left $chars $st.col $cuts)} } else { $end_of_line_above }
    } else if $action == "word-forward" {
        if $st.col < $len { {line: $st.line, col: (word-right $chars $st.col $cuts)} } else { $start_of_line_below }
    } else if $action == "line-down" {
        {line: ($st.line + 1), col: $st.col}
    } else if $action == "line-up" {
        {line: ($st.line - 1), col: $st.col}
    } else if $action == "paragraph-backward" {
        paragraph-target "backward" $plain $st.line
    } else if $action == "paragraph-forward" {
        paragraph-target "forward" $plain $st.line
    } else if $action == "page-up" {
        {line: ($st.line - $page), col: $st.col}
    } else if $action == "page-down" {
        {line: ($st.line + $page), col: $st.col}
    } else if $action == "line-start" {
        {line: $st.line, col: 0}
    } else if $action == "line-end" {
        {line: $st.line, col: $len}
    } else if $action == "line-indent-start" {
        # The first non-blank character; the viewer cannot tell code from a comment, so M-o stops at the last
        # non-blank character instead of before a trailing comment.
        let blank = ($chars | take while {|c| $c =~ '^\s$' } | length)
        {line: $st.line, col: $blank}
    } else if $action == "line-code-end" {
        let trail = ($chars | reverse | take while {|c| $c =~ '^\s$' } | length)
        {line: $st.line, col: ($len - $trail)}
    } else if $action == "buffer-start" {
        {line: 0, col: 0}
    } else if $action == "buffer-end" {
        {line: $last_line, col: (($plain | get $last_line) | split chars | length)}
    } else {
        null
    }
}

# The cursor target of an arrow, Home, End, or paging key, or null for any other key.
def key-target [st: record, code: string, plain: list<string>, page: int] {
    let len = (($plain | get $st.line) | split chars | length)
    if $code == "left" {
        {line: $st.line, col: ($st.col - 1)}
    } else if $code == "right" {
        {line: $st.line, col: ($st.col + 1)}
    } else if $code == "up" {
        {line: ($st.line - 1), col: $st.col}
    } else if $code == "down" {
        {line: ($st.line + 1), col: $st.col}
    } else if $code == "home" {
        {line: $st.line, col: 0}
    } else if $code == "end" {
        {line: $st.line, col: $len}
    } else if ($code == "pageup" or $code == "page_up") {
        {line: ($st.line - $page), col: $st.col}
    } else if ($code == "pagedown" or $code == "page_down") {
        {line: ($st.line + $page), col: $st.col}
    } else {
        null
    }
}

def handle-mouse [st: record, e: any, plain: list<string>, marked: list<string>, height: int] {
    let kind = $e.kind
    if $kind == "Left_down" or $kind == "Left_drag" {
        if $e.row >= $height { return $st }
        let line = (clamp ($st.top + $e.row) 0 (($plain | length) - 1))
        let idx = (index-at (line-cells ($marked | get $line)) ($st.left + $e.col))
        return (move-to $st $line $idx ($kind == "Left_drag") $plain $height)
    }
    if $kind == "scroll_up" or $kind == "scroll_down" {
        let delta = if $kind == "scroll_up" { -3 } else { 3 }
        let top = (clamp ($st.top + $delta) 0 (max-top $plain $height))
        let last = ([($top + $height - 1), (($plain | length) - 1)] | math min)
        let line = (clamp $st.line $top $last)
        let len = (($plain | get $line) | split chars | length)
        return ($st | upsert top $top | upsert line $line | upsert col (clamp $st.col 0 $len))
    }
    $st
}

def handle [st: record, e: any, plain: list<string>, marked: list<string>, height: int, table: list] {
    if $e.type == "mouse" {
        return (handle-mouse $st $e $plain $marked $height)
    }
    let code = ($e | get -o code | default "")
    let mods = ($e | get -o modifiers | default [])
    let ctrl = ("keymodifiers(control)" in $mods)
    let shift = ("keymodifiers(shift)" in $mods)
    let alt = ("keymodifiers(alt)" in $mods)
    let page = ([($height - 1), 1] | math max)
    if ($code == "q") and ($mods | is-empty) { return ($st | upsert quit true) }
    if $code == "esc" { return ($st | upsert sel false | upsert layer false | upsert msg "") }
    let note = (notation $code $ctrl $alt $shift)
    let hits = ($table | where key == $note)
    let action = if ($hits | is-empty) { "" } else { ($hits | first).name }
    if $action == "clear" { return ($st | upsert sel false | upsert layer false | upsert msg "") }
    # C-q closes the viewer; C-j is the input region key, which goes back to the prompt.
    if $action in ["quit", "region-input"] { return ($st | upsert quit true) }
    if $action == "select-toggle" {
        if $st.layer {
            return ($st | upsert layer false | upsert sel false)
        }
        return ($st | upsert layer true | upsert sel true | upsert al $st.line | upsert ac $st.col)
    }
    if $action in ["select-line", "select-paragraph", "select-all"] {
        let r = (select-range $action $st $plain)
        let s1 = ($st | upsert sel true | upsert layer true | upsert al $r.s.line | upsert ac $r.s.col)
        return (fit-top ($s1 | upsert line $r.e.line | upsert col $r.e.col) $height)
    }
    if ($action == "copy") or (($code == "y") and ($mods | is-empty)) {
        let text = (selection-text $st $plain)
        if ($text | is-empty) { return ($st | upsert msg "No selection") }
        # wl-copy keeps running after it forks to serve the clipboard. Its output must not stay on this terminal,
        # or kitty keeps the overlay open after q.
        $text | ^wl-copy out> /dev/null err> /dev/null
        return ($st | upsert layer false | upsert msg ("Copied " + ($text | str length | into string) + " chars"))
    }
    let words = if $action == "word-forward" or $action == "word-backward" {
        let text = ($plain | get $st.line)
        if ($action == "word-forward" and $st.col < ($text | split chars | length)) or ($action == "word-backward" and $st.col > 0) {
            word-cuts $st $text
        } else { null }
    } else { null }
    let t = if ($hits | is-empty) {
        key-target $st $code $plain $page
    } else {
        action-target $st $action $plain $page (if $words == null { [] } else { $words.cuts })
    }
    if $t == null { return $st }
    let updated = if $words == null { $st } else { $st | upsert word_cache $words.cache }
    # Shift on an arrow selects. In the selection layer every motion extends the selection; otherwise a motion ends it.
    let arrow_shift = ($shift and ($hits | is-empty))
    move-to $updated $t.line $t.col ($arrow_shift or $st.layer) $plain $height
}

# The selection of select-line (the cursor line), select-paragraph (the lines between blank lines around the
# cursor), or select-all, as {s, e} positions.
def select-range [action: string, st: record, plain: list<string>] {
    let last = (($plain | length) - 1)
    let end_of = {|l| {line: $l, col: (($plain | get $l) | split chars | length)} }
    if $action == "select-all" {
        return {s: {line: 0, col: 0}, e: (do $end_of $last)}
    }
    if $action == "select-line" {
        return {s: {line: $st.line, col: 0}, e: (do $end_of $st.line)}
    }
    mut lo = $st.line
    while ($lo > 0) and (($plain | get ($lo - 1)) != "") { $lo = $lo - 1 }
    mut hi = $st.line
    while ($hi < $last) and (($plain | get ($hi + 1)) != "") { $hi = $hi + 1 }
    {s: {line: $lo, col: 0}, e: (do $end_of $hi)}
}

# Restores the terminal settings saved by stty -g.
def restore-tty [saved: string] {
    if $saved != "" {
        ^stty -F /dev/tty $saved | complete | ignore
    }
}

def main [] {
    # Re-exec before reading scrollback so the viewer gets the original stdin
    # and TTY. The supervisor sets this marker even on a socket setup failure.
    if ($env.MOTION_WORD_SOCKET? == null) and (which scrollback-word-broker | is-not-empty) {
        exec scrollback-word-broker run $nu.current-exe --no-config-file ($env.FILE_PWD | path join "scrollback.nu")
    }
    let raw = (open --raw /dev/stdin | str replace -r '\n+$' '')
    let marked = if ($raw | is-empty) { [""] } else { $raw | lines | each {|l| mark-sgr $l } }
    let plain = ($marked | each {|m| plain-of $m })
    let table = (motion-table (open --raw ($env.FILE_PWD | path join ".." "motion" "keys.json") | from json | get actions))
    let size0 = (term size)
    let h0 = ($size0.rows - 1)
    mut st = {line: (($plain | length) - 1), col: 0, sel: false, layer: false, al: 0, ac: 0, top: ([(($plain | length) - $h0), 0] | math max), left: 0, quit: false, msg: "", word_cache: []}
    # Between input listen calls the tty is in cooked mode, so keys typed while a frame is drawn are echoed
    # onto the screen and scroll it. Echo, line buffering and signals stay off for the whole session; the
    # settings found at start are restored at exit.
    let saved = (try { ^stty -F /dev/tty -g | str trim } catch { "" })
    if $saved != "" { ^stty -F /dev/tty -echo -icanon -isig | complete | ignore }
    # kitty keyboard protocol: Ctrl+Shift and Ctrl+H/J/K/L arrive as distinct keys. Popped on exit.
    print -n "\u{1b}[?25l\u{1b}[>1u\u{1b}[2J"
    mut cache = []
    mut drawn = {left: -1, cols: -1, rows: -1, cur: -1, lo: -1, hi: -2}
    try {
        loop {
            let size = (term size)
            let height = ($size.rows - 1)
            $st = (fit-top $st $height)
            $st = (follow-cursor $st (line-cells ($marked | get $st.line)) $size.columns)
            # Immutable copies for the row closure below.
            let v = $st
            let old_cache = $cache
            let old = $drawn
            let sl = (sel-lines $v)
            let sel = (sel-range $v)
            let view_same = (($v.left == $old.left) and ($size.columns == $old.cols) and ($size.rows == $old.rows))
            let rows = (0..($height - 1) | each {|r|
                let li = ($v.top + $r)
                if $li >= ($marked | length) {
                    {k: -1, s: "\u{1b}[2K\u{1b}[0m~"}
                } else {
                    let hit = (if ($view_same and (not (row-dirty $li $v $old $sl))) { cached-row $old_cache $li } else { null })
                    if $hit == null {
                        {k: $li, s: (render-row (line-cells ($marked | get $li)) $li (if $li == $v.line { $v.col } else { -1 }) $sel $v.left $size.columns)}
                    } else {
                        {k: $li, s: $hit}
                    }
                }
            })
            print -n (frame $v $marked $size ($rows | get s))
            $cache = ($rows | where k >= 0)
            $drawn = {left: $v.left, cols: $size.columns, rows: $size.rows, cur: $v.line, lo: $sl.lo, hi: $sl.hi}
            $st = (handle $st (input listen --types [key mouse]) $plain $marked $height $table)
            if $st.quit { break }
        }
    } catch {|err|
        restore-tty $saved
        error make {msg: $err.msg}
    }
    restore-tty $saved
    print -n "\u{1b}[<1u\u{1b}[?25h\u{1b}[0m\u{1b}[H\u{1b}[2J"
}



