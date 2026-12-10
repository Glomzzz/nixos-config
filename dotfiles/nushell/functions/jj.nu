# jj with a push step for interactive nushell. "jj git push" signs the commits it is about to push that are yours
# (mine()) and keeps their committer times (scripts/jj-sign-push.nu --presign), then runs the real push with the same arguments.
# Other jj commands pass through unchanged, and so does a push with --dry-run, --help or --version: nothing is
# signed for those.
#
# The push step is a command named "jj git push". nu_scripts' jj module declares an extern with that name, and
# a later def with the same name takes precedence, so this file must be sourced after that module.
#
# Unpushed local commits above the commits it sends are restored after signing: their committer times and
# messages are set back, and they stay unsigned (see scripts/jj-sign-push.nu).
def --wrapped "jj git push" [...args: string] {
    if not (jj-report-only $args) { jj-presign $args }
    ^jj git push ...$args
}

# Global options before `git push` (-R, --config, --color, ...) stop a signing push with an error: the signing
# step runs in the current repository and cannot see them. Use jjsp, or ^jj.
def --wrapped jj [...args: string] {
    let global_push = ($args | window 2 | enumerate | any {|e| ($e.index > 0) and ($e.item == ["git" "push"]) })
    if $global_push and (not (jj-report-only $args)) {
        error make {msg: 'jj: global options before git push are not supported; nothing signed or pushed. Use jjsp, or ^jj.'}
    }
    ^jj ...$args
}

# True for a push that only reports (--dry-run), or asks for help or the version: nothing is signed for it.
def jj-report-only [args: list<string>] {
    $args | any {|a| $a in ['--dry-run' '--help' '-h' '--version' '-V'] }
}

# Signs what `jj git push <push_args>` would send. The dry run names each bookmark or tag with its new
# target commit, and those commits go to jj-sign-push.nu --presign. Nothing is signed when the dry run
# names no target. Any failure stops before the real push.
def jj-presign [push_args: list<string>] {
    let script = ($env.HOME | path join nixos-config scripts jj-sign-push.nu)
    let remote_opts = ($push_args | where {|a| ($a == '--remote') or ($a | str starts-with '--remote=') } | length)
    if $remote_opts > 1 {
        error make {msg: 'jj: several --remote options; nothing signed or pushed. Use jjsp, or ^jj.'}
    }
    let preview = (^jj --color=never git push ...$push_args --dry-run | complete)
    if $preview.exit_code != 0 {
        error make {msg: $"jj git push --dry-run failed; nothing signed or pushed: ($preview.stderr | str trim)"}
    }
    let targets = (($preview.stdout + $preview.stderr) | lines | each {|l|
        let hit = ($l | parse -r '\[(?:add to|.* to) (?P<id>[0-9a-f]{8,})\]')
        if ($hit | is-empty) { null } else { $hit | first | get id }
    } | compact | uniq)
    if ($targets | is-empty) { return }
    let r = (^nu --no-config-file $script ($targets | str join '|') --presign --remote (jj-push-remote $push_args) | complete)
    if ($r.stdout | str trim | is-not-empty) { print ($r.stdout | str trim) }
    if $r.exit_code != 0 {
        error make {msg: $"presign failed; nothing pushed: ($r.stderr | str trim)"}
    }
}

# The remote named by --remote NAME or --remote=NAME; origin when none is given.
def jj-push-remote [push_args: list<string>] {
    let at = ($push_args | enumerate | where {|e| $e.item == "--remote" })
    let inline = ($push_args | where {|a| $a | str starts-with '--remote=' })
    if ($at | is-not-empty) {
        let i = (($at | first | get index) + 1)
        $push_args | get $i
    } else if ($inline | is-not-empty) {
        $inline | first | str replace '--remote=' ''
    } else {
        'origin'
    }
}
