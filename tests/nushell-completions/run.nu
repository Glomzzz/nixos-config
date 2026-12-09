#!/usr/bin/env -S nu --no-config-file
# Checks the completion routes of dotfiles/nushell/completions.nu and the command completions of a build. Prints each
# case with a boolean and exits 1 when one fails. carapace and fish must be on PATH.
#
#   nu tests/nushell-completions/run.nu <nushell-command-completions.nu> --extras <nu-scripts-extras.nu> [<completions.nu> [<wrapper.nu>]]
#
# The first argument is the generated file of the build under test (programs.nushell.commandCompletions in
# modules/home/shell/nushell.nix); its store path is in the source lines of the generated config.nu. It loads after
# completions.nu, as in the real config, because the ssh wrapper names its completer. The second argument defaults to
# this checkout's dotfiles/nushell/completions.nu, the third to dotfiles/nushell/functions/jj.nu, which must load after
# the generated file. --extras takes the generated file of the other nu_scripts modules (programs.nushell.nuScriptsModules).

# Runs EXPR in a fresh nushell, after sourcing FILES in order, in an empty working directory. Returns the JSON value.
def run-nu [files: list<string>, expr: string] {
    let dir = (^mktemp -d | str trim)
    let sources = ($files | each {|f| 'source "' + $f + '"; ' } | str join '')
    let r = (do { cd $dir; ^nu --no-config-file -c ($sources + $expr + ' | to json') | complete })
    ^rm -rf $dir
    if $r.exit_code != 0 { error make {msg: $r.stderr} }
    $r.stdout | str trim | from json
}

# Commands on PATH that a nu_scripts completion module covers but the generated file does not declare. The nu_scripts
# root comes from the module paths in the generated file; its "# commands:" header lists the declared commands. Each
# module is sourced on its own, since some do not export their externs.
def undeclared [generated: string] {
    let lines = (open --raw $generated | lines)
    let declared = ($lines | first | str replace '# commands: ' '' | split row ' ')
    let root = ($lines | parse --regex '(?<root>/nix/store/[^ ]+)/custom-completions/' | get root | first)
    ls ($root | path join custom-completions) | where type == dir | get name
    | each {|d| $d | path join $"($d | path basename)-completions.nu" }
    | where {|f| $f | path exists }
    | par-each {|f| run-nu [$f] "scope commands | where type == external | get name | each {|n| $n | split row ' ' | first } | uniq" }
    | flatten
    | uniq
    | where {|c| ($c not-in $declared) and (which -a $c | where type == external | is-not-empty) }
    | sort
}

def main [generated: string, completions: string = "", wrapper: string = "", --extras: string] {
    if $extras == null { error make {msg: "--extras <nu-scripts-extras.nu> is required"} }
    let completions = (if $completions == "" { $env.FILE_PWD | path join ".." ".." "dotfiles" "nushell" "completions.nu" } else { $completions })
    let wrapper = (if $wrapper == "" { $env.FILE_PWD | path join ".." ".." "dotfiles" "nushell" "functions" "jj.nu" } else { $wrapper })
    for tool in [carapace fish] {
        if (which $tool | is-empty) { error make {msg: $"($tool) is not on PATH"} }
    }
    let config = ($env.FILE_PWD | path join ".." ".." "dotfiles" "nushell" "config.nu")
    let missing = (undeclared $generated)
    let cases = [
        {name: "nu_scripts defines the nix build extern", ok: (run-nu [$completions $generated] "scope commands | where name == 'nix build' | is-not-empty")}
        {name: "nu_scripts defines the git extern (its completer handles the subcommands)", ok: (run-nu [$completions $generated] "scope commands | where name == 'git' | is-not-empty")}
        {name: "nu_scripts defines the gh, adb, fastboot, as, curl and less externs", ok: (run-nu [$completions $generated] "[gh adb fastboot as curl less] | all {|c| scope commands | where name == $c and type == 'external' | is-not-empty }")}
        {name: ("every command on PATH with a nu_scripts completion module is declared" + (if ($missing | is-empty) { "" } else { $" \(missing: ($missing | str join ' ')\)" })), ok: ($missing | is-empty)}
        {name: "just's generated extern is loaded", ok: (run-nu [$completions $generated] "scope commands | where name == 'just' and type == 'external' | is-not-empty")}
        {name: "niri's generated extern is loaded", ok: (run-nu [$completions $generated] "scope commands | where name == 'niri msg' and type == 'external' | is-not-empty")}
        {name: "ssh is the SHELL wrapper", ok: (run-nu [$completions $generated] "view source ssh | str contains 'SHELL'")}
        {name: "jj git push is the wrapper's def, so the signing step runs", ok: (try { run-nu [$completions $generated $wrapper] "view source 'jj git push' | str contains 'jj-presign'" } catch { false })}
        {name: "ns is defined", ok: (run-nu [$extras] "scope commands | where name == 'ns' | is-not-empty")}
        {name: "history timing and history top are defined", ok: (run-nu [$extras] "['history timing' 'history top'] | all {|c| scope commands | where name == $c | is-not-empty }")}
        {name: "xl expands to eza --long", ok: ((run-nu [$extras] "scope aliases | where name == 'xl' | get expansion | first") == 'eza --long')}
        {name: "cd runs the nuenv and dynamic-load hooks", ok: (run-nu [$extras $config] "let codes = ($env.config.hooks.env_change.PWD | get code); ($codes | any {|c| $c | str contains '.env.nu' }) and ($codes | any {|c| $c | str contains 'overlay use ~/.nu' })")}
        {name: "an unknown command runs the did-you-mean hook", ok: ((run-nu [$extras $config] '$env.config.hooks.command_not_found | describe') == 'closure')}
        {name: "the kitty and vterm pre_prompt hooks are kept", ok: (run-nu [$extras $config] "let hooks = ($env.config.hooks.pre_prompt | each {|c| view source $c } | str join ' '); ($hooks | str contains '__kitty_state') and ($hooks | str contains '__vterm_pre_prompt')")}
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
