#!/usr/bin/env -S nu --no-config-file
# Share selected settings through the checkout while each program keeps writing its own local file.
#
# Usage: dotfiles-sync           list synced keys whose local value differs from the checkout
#        dotfiles-sync apply     bring checkout changes into the local files (also run by Home Manager activation)
#        dotfiles-sync pull      copy local changes of synced keys back into the checkout
#
# The top-level keys of a tracked JSON file are the synced ones; everything else in the local file stays local.
# The last applied copy of each tracked file is remembered, so a merge is three-way: a local change survives
# until the checkout changes the same value, and then the checkout wins with a notice.

def repo [] { $env.DOTFILES_SYNC_REPO? | default ($env.HOME | path join nixos-config dotfiles) }

def state-dir [] { $env.XDG_STATE_HOME? | default ($env.HOME | path join .local state) | path join dotfiles-sync }

def json-targets [] {
    [
        {name: plannotator, tracked: (repo | path join plannotator settings.json), live: ($env.HOME | path join .local share plannotator config.json)}
        {name: pi, tracked: (repo | path join pi agent settings.shared.json), live: (repo | path join pi agent settings.json)}
    ]
}

# Each live AGENTS.md is the shared text followed by whatever Plannotator wrote into it on this host.
def agents-targets [] {
    [
        {name: pi, live: (repo | path join pi agent AGENTS.md)}
        {name: codex, live: (repo | path join codex AGENTS.md)}
    ]
}

def read-json [file: path]: nothing -> record {
    if ($file | path exists) { open --raw $file | from json } else { {} }
}

# Rename over the destination, so a program never reads a half-written file and a leftover link is replaced.
def write [file: path, text: string] {
    mkdir ($file | path dirname)
    let tmp = $"($file).dotfiles-sync"
    $text | save --force $tmp
    ^mv -f $tmp $file
}

def write-json [file: path, value: record] { write $file $"($value | to json --indent 2)\n" }

def is-record []: any -> bool { ($in | describe) starts-with record }

# Apply what changed from `base` to `incoming` onto `local`. Keys that `incoming` does not have are left alone.
def merge [base: record, local: record, incoming: record, prefix: string]: nothing -> record {
    $incoming | columns | reduce --fold {value: $local, replaced: []} {|key, acc|
        let new = ($incoming | get $key)
        let known = ($key in ($base | columns))
        let changed = not $known or (($base | get $key) != $new)
        if $key not-in ($local | columns) {
            if $changed { $acc | update value ($acc.value | insert $key $new) } else { $acc }
        } else {
            let old = ($local | get $key)
            if ($old | is-record) and ($new | is-record) {
                let previous = (if $known and (($base | get $key) | is-record) { $base | get $key } else { {} })
                let inner = (merge $previous $old $new $"($prefix)($key).")
                $acc | update value ($acc.value | update $key $inner.value) | update replaced ($acc.replaced ++ $inner.replaced)
            } else if not $changed or $old == $new {
                $acc
            } else {
                let local_edit = (not $known or $old != ($base | get $key))
                $acc
                | update value ($acc.value | update $key $new)
                | update replaced (if $local_edit { $acc.replaced ++ [$"($prefix)($key)"] } else { $acc.replaced })
            }
        }
    }
}

def apply-json [target: record] {
    if not ($target.tracked | path exists) { return }
    let tracked = (read-json $target.tracked)
    let base_file = (state-dir | path join $"($target.name).json")
    let live = (read-json $target.live)
    let merged = (merge (read-json $base_file) $live $tracked "")
    for key in $merged.replaced { print $"dotfiles-sync: ($target.name): the checkout replaced the local value of ($key)" }
    # A link left by an earlier generation becomes a regular file, even when nothing changed.
    if $merged.value != $live or ($target.live | path type) != "file" { write-json $target.live $merged.value }
    write-json $base_file $tracked
}

def apply-agents [target: record] {
    let shared = (repo | path join shared AGENTS.md)
    if not ($shared | path exists) { return }
    let text = (open --raw $shared | str trim)
    let current = (if ($target.live | path exists) { open --raw $target.live } else { "" })
    let marked = '(?s)<!-- plannotator-inbox:start.*?<!-- plannotator-inbox:end -->'
    let blocks = ($current | parse --regex $"\(?<block>($marked))" | get block)
    let hand = ($current | str replace --all --regex $marked '' | str trim)
    let base_file = (state-dir | path join $"AGENTS.($target.name).md")
    let base = (if ($base_file | path exists) { open --raw $base_file | str trim } else { "" })
    if $hand != "" and $hand != $text and $hand != $base {
        write $"($target.live).bak" $current
        print $"dotfiles-sync: ($target.live) had local text; kept a copy in ($target.live).bak"
    }
    let result = $"([$text] ++ $blocks | str join "\n\n")\n"
    if $result != $current { write $target.live $result }
    write $base_file $"($text)\n"
}

def "main apply" [] {
    # One broken file must not stop the others, or the activation that runs this.
    for target in (json-targets) {
        try { apply-json $target } catch {|e| print --stderr $"dotfiles-sync: ($target.name): ($e.msg)" }
    }
    for target in (agents-targets) {
        try { apply-agents $target } catch {|e| print --stderr $"dotfiles-sync: ($target.live): ($e.msg)" }
    }
}

def "main pull" [] {
    for target in (json-targets) {
        if not ($target.tracked | path exists) or not ($target.live | path exists) { continue }
        let tracked = (read-json $target.tracked)
        let live = (read-json $target.live)
        let base_file = (state-dir | path join $"($target.name).json")
        let base = (read-json $base_file)
        # Only values edited here since the last apply, so an incoming change not yet applied is not undone.
        let result = ($tracked | columns | reduce --fold $tracked {|key, acc|
            let edited = $key in ($live | columns) and ($key not-in ($base | columns) or ($live | get $key) != ($base | get $key))
            if $edited and ($live | get $key) != ($tracked | get $key) {
                print $"dotfiles-sync: ($target.name): pulled ($key)"
                $acc | update $key ($live | get $key)
            } else {
                $acc
            }
        })
        if $result != $tracked {
            write-json $target.tracked $result
            write-json $base_file $result
        }
    }
}

def main [] {
    let differing = (json-targets | each {|target|
        let tracked = (read-json $target.tracked)
        let live = (read-json $target.live)
        $tracked | columns
        | where {|key| $key not-in ($live | columns) or ($live | get $key) != ($tracked | get $key) }
        | each {|key| {file: $target.name, key: $key} }
    } | flatten)
    if ($differing | is-empty) { print 'dotfiles-sync: no synced key differs' } else { $differing }
}
