# External-command completion, routed by command (modules/home/shell/nushell.nix).
# The Nix extraConfig sources this file, before config.nu, and only there: the build installs carapace and fish
# for it, so the completer does not check for them at each Tab. Wrapper signatures name nu-complete-external,
# which must exist when those files are parsed.
#
# Nushell calls the external completer only for a command with no extern and no def. An extern (the nu_scripts
# modules, just, niri) completes itself. A def hides its command from both, so a wrapper names the completer for
# its rest argument instead: `def --wrapped jj [...args: string@nu-complete-external]`.
#
# Route: carapace first. When carapace has no candidates, fish's completion engine answers with `complete -C`,
# which builds its candidates from its own data and from the command's --help or man page. When neither answers,
# the completer returns null, and nushell lists file names.

# Candidates from carapace; empty when carapace fails or has none.
def complete-carapace [spans: list<string>] {
    let r = (with-env {CARAPACE_SHELL: 'nushell'} { ^carapace ($spans | first) nushell ...$spans | complete })
    if $r.exit_code != 0 or ($r.stdout | str trim | is-empty) { return [] }
    let candidates = ($r.stdout | from json)
    # carapace reports its own failures (for example jj outside a repository) as an ERR candidate.
    if ($candidates | any {|c| $c.value == 'ERR'}) { [] } else { $candidates }
}

# Candidates from fish's engine. --no-config skips fish's config, which nushell does not use. For a command fish
# has no data for, fish lists the files of the working directory; those are left to nushell, so the result is empty.
def complete-fish [spans: list<string>] {
    let r = (with-env {NU_COMPLETE_LINE: ($spans | str join ' ')} {
        ^fish --no-config -c 'complete -C $NU_COMPLETE_LINE' | complete
    })
    if $r.exit_code != 0 { return [] }
    let rows = ($r.stdout | lines | where {|line| $line != ''} | each {|line|
        let parts = ($line | split row (char tab))
        {value: ($parts | first), description: ($parts | get -o 1 | default '')}
    })
    if ($rows | all {|row| ($row.value | path expand | path exists)}) { [] } else { $rows }
}

# Candidates for a command line (spans.0 is the command); null when no route answers.
def complete-external-spans [spans: list<string>] {
    let carapace = (complete-carapace $spans)
    if ($carapace | is-not-empty) { return $carapace }
    let fish = (complete-fish $spans)
    if ($fish | is-not-empty) { $fish } else { null }
}

# Completer for a wrapper's rest argument. The context is the line typed so far.
def nu-complete-external [context: string] {
    complete-external-spans ($context | split row ' ')
}

# Some nushell versions pass the spans as a record with a command field.
$env.config.completions.external.completer = {|place|
    let spans = (if ($place | describe) =~ 'record' { $place.command } else { $place })
    complete-external-spans $spans
}
