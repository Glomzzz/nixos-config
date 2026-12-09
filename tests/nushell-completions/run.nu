#!/usr/bin/env -S nu --no-config-file
# Checks the completion routes of dotfiles/nushell/completions.nu and the nu_scripts modules of a build. Prints each
# case with a boolean and exits 1 when one fails. carapace and fish must be on PATH.
#
#   nu tests/nushell-completions/run.nu <nu-scripts-completions.nu> [<completions.nu> [<wrapper.nu>]]
#
# The first argument is the generated nu_scripts file of the build under test; its store path is in the source lines of
# the generated config.nu. The second defaults to this checkout's dotfiles/nushell/completions.nu, the third to
# dotfiles/nushell/functions/jj.nu, which must load after the generated file.

# Runs EXPR in a fresh nushell, after sourcing FILES in order, in an empty working directory. Returns the JSON value.
def run-nu [files: list<string>, expr: string] {
    let dir = (^mktemp -d | str trim)
    let sources = ($files | each {|f| 'source "' + $f + '"; ' } | str join '')
    let r = (do { cd $dir; ^nu --no-config-file -c ($sources + $expr + ' | to json') | complete })
    ^rm -rf $dir
    if $r.exit_code != 0 { error make {msg: $r.stderr} }
    $r.stdout | str trim | from json
}

def main [generated: string, completions: string = "", wrapper: string = ""] {
    let completions = (if $completions == "" { $env.FILE_PWD | path join ".." ".." "dotfiles" "nushell" "completions.nu" } else { $completions })
    let wrapper = (if $wrapper == "" { $env.FILE_PWD | path join ".." ".." "dotfiles" "nushell" "functions" "jj.nu" } else { $wrapper })
    for tool in [carapace fish] {
        if (which $tool | is-empty) { error make {msg: $"($tool) is not on PATH"} }
    }
    let cases = [
        {name: "nu_scripts defines the nix build extern", ok: (run-nu [$generated] "scope commands | where name == 'nix build' | is-not-empty")}
        {name: "nu_scripts defines the git extern (its completer handles the subcommands)", ok: (run-nu [$generated] "scope commands | where name == 'git' | is-not-empty")}
        {name: "jj git push is the wrapper's def, so the signing step runs", ok: (try { run-nu [$generated $wrapper] "view source 'jj git push' | str contains 'jj-presign'" } catch { false })}
        {name: "external completer is installed", ok: ((run-nu [$completions] '$env.config.completions.external.completer | describe') == 'closure')}
        {name: "carapace answers restic", ok: ((run-nu [$completions] 'complete-external-spans ["restic" ""]') | is-not-empty)}
        {name: "fish answers loginctl", ok: ((run-nu [$completions] 'complete-external-spans ["loginctl" ""]') | get value | any {|v| $v == 'activate'})}
        {name: "unknown command falls back to file names", ok: ((run-nu [$completions] 'complete-external-spans ["nosuchcmd-xyz" ""]') == null)}
        {name: "unknown command with a path falls back to file names", ok: ((run-nu [$completions] 'complete-external-spans ["nosuchcmd-xyz" "./"]') == null)}
        {name: "wrapper completer routes the line typed so far", ok: ((run-nu [$completions] 'nu-complete-external "restic "') | is-not-empty)}
        {name: "carapace error candidates are dropped (jj outside a repository)", ok: ((run-nu [$completions] 'complete-external-spans ["jj" "git" "push" "--bookmark" ""] | default [] | where value == "ERR" | is-empty') == true)}
    ]
    for c in $cases { print ($c.name + ": " + ($c.ok | into string)) }
    if ($cases | any {|c| not $c.ok }) { exit 1 }
}
