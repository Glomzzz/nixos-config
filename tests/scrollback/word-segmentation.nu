# Run inside the per-viewer broker, with a synthetic stdin line to check inheritance.
# Read only process metadata for this test viewer and its parent broker.
def helper-pid [viewer: int] {
    let broker = (open --raw $'/proc/($viewer)/status' | lines | where {|line| $line starts-with 'PPid:'} | first | split row ':' | last | str trim | into int)
    let children = (open --raw $'/proc/($broker)/task/($broker)/children' | split words | each {|id| $id | into int} | where {|id| $id != $viewer})
    if ($children | length) != 1 { error make {msg: 'expected one viewer helper'} }
    let child = ($children | first)
    if (open --raw $'/proc/($child)/comm' | str trim) != 'cnws' { error make {msg: 'unexpected helper executable'} }
    $child
}
def main [] {
    source ../../dotfiles/nushell/scrollback.nu
    if (open --raw /dev/stdin) != 'synthetic stdin' { error make {msg: 'viewer stdin changed'} }
    let socket = $env.MOTION_WORD_SOCKET
    let cold_start = (date now)
    let ready = (1..30 | each {|attempt| $attempt}) | any {|_|
        let check = ('中文分词' | ^scrollback-word-broker cuts | complete)
        if $check.exit_code == 0 { true } else { sleep 50ms; false }
    }
    if not $ready { error make {msg: 'word helper did not start'} }
    let cold = (date now) - $cold_start
    let pid = (helper-pid $nu.pid)
    let samples = (open ($env.FILE_PWD | path join 'word-segmentation.json'))
    let warm_start = (date now)
    for sample in $samples {
        let response = ($sample.text | ^scrollback-word-broker cuts | complete)
        if $response.exit_code != 0 or ($response.stdout | from json) != $sample.cuts {
            error make {msg: 'broker word cuts differ from the shared fixture'}
        }
    }
    let warm = ((date now) - $warm_start) / ($samples | length)
    if (helper-pid $nu.pid) != $pid { error make {msg: "viewer did not reuse the helper"} }
    if (word-columns "𠮷︀中文" [4]) != null or (word-columns "𠮷︀中文" [7]) != [2] {
        error make {msg: 'viewer rounded an invalid grapheme boundary'}
    }
    let plain = ['𠮷中文分词。', '短词']
    let table = (motion-table (open ($env.FILE_PWD | path join '..' '..' 'dotfiles' 'motion' 'keys.json') | get actions))
    # Word motion is M-H and M-L (ryzome decision 0017); the selection layer (M-SPC) makes a motion select.
    let left = {type: key, code: H, modifiers: ['keymodifiers(alt)', 'keymodifiers(shift)']}
    let right = {type: key, code: L, modifiers: ['keymodifiers(alt)', 'keymodifiers(shift)']}
    let st = {line: 0, col: 0, sel: false, layer: false, al: 0, ac: 0, top: 0, left: 0, quit: false, msg: '', word_cache: []}
    let selecting = (handle $st {type: key, code: ' ', modifiers: ['keymodifiers(alt)']} $plain $plain 8 $table)
    let first = (handle $selecting $right $plain $plain 8 $table)
    if ($first | select line col sel al ac) != {line: 0, col: 1, sel: true, al: 0, ac: 0} {
        error make {msg: 'viewer did not select to the supplementary Han boundary'}
    }
    with-env {MOTION_WORD_SOCKET: ''} {
        let next = (handle $first $right $plain $plain 8 $table)
        if ($next | select line col sel al ac) != {line: 0, col: 3, sel: true, al: 0, ac: 0} {
            error make {msg: 'viewer cached motion or anchor failed without the socket'}
        }
        if (selection-text $next $plain) != '𠮷中文' { error make {msg: 'viewer copied the wrong span'} }
        let reverse = (handle $next $left $plain $plain 8 $table)
        if $reverse.col != 1 or $reverse.ac != 0 { error make {msg: 'viewer reverse or anchor failed'} }
    }
    let wrap = (handle ($st | update col 6) $right $plain $plain 8 $table)
    if $wrap.line != 1 or $wrap.col != 0 { error make {msg: 'viewer line wrapping changed'} }
    with-env {MOTION_WORD_SOCKET: ($socket + '-missing')} {
        let fallback = (handle $st $right $plain $plain 8 $table)
        if $fallback.col != 6 { error make {msg: 'viewer fallback changed'} }
    }
    # The caller verifies the socket directory and helper PID are both gone.
    {directory: ($socket | path dirname), pid: $pid, cold: ($cold | into string), warm: ($warm | into string)} | to json -r
}
