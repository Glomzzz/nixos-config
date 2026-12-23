# Run with nu --no-config-file tests/dotfiles-sync/run.nu on either macOS or Linux.
use std/assert

def main [] {
    let root = (^mktemp -d | str trim)
    let repo = ($root | path join repo)
    let home = ($root | path join home)
    mkdir ($repo | path join plannotator) ($repo | path join pi agent) ($repo | path join codex) ($repo | path join shared) ($home | path join .local share plannotator)
    let tracked = ($repo | path join plannotator settings.json)
    let live = ($home | path join .local share plannotator config.json)
    let script = ($env.FILE_PWD | path join .. .. modules home dotfiles sync.nu)
    let sync = {|args: list<string>|
        with-env {HOME: $home, DOTFILES_SYNC_REPO: $repo, XDG_STATE_HOME: ($root | path join state)} {
            let r = (^$nu.current-exe --no-config-file $script ...$args | complete)
            assert equal $r.exit_code 0 $r.stderr
            $r.stdout
        }
    }
    let put = {|file: path, value: record| $value | to json | save --force $file }

    # The link an earlier generation made becomes a local file; unsynced keys survive.
    let old = ($root | path join old.json)
    do $put $old {theme: dark, size: 15, view: {a: 1, b: 2}, rules: mine}
    ^ln -s $old $live
    do $put $tracked {theme: dark, size: 15, view: {a: 1, b: 2}}
    do $sync [apply]
    assert equal ($live | path type) file
    assert equal (open $live) {theme: dark, size: 15, view: {a: 1, b: 2}, rules: mine}

    # A local change survives a repeated apply and is listed.
    do $put $live {theme: light, size: 15, view: {a: 9, b: 2}, rules: mine}
    do $sync [apply]
    assert equal (open $live).theme light
    assert str contains (do $sync []) theme

    # A checkout change applies beside it; a change on both sides takes the checkout's value and says so.
    do $put $tracked {theme: dark, size: 17, view: {a: 1, b: 3}}
    let out = (do $sync [apply])
    assert equal (open $live) {theme: light, size: 17, view: {a: 9, b: 3}, rules: mine}
    assert not ($out | str contains replaced)
    do $put $tracked {theme: system, size: 17, view: {a: 1, b: 3}}
    assert str contains (do $sync [apply]) 'local value of theme'
    assert equal (open $live).theme system

    # Pull copies local edits of synced keys only, and never undoes a change that is not applied yet.
    do $put $live {theme: system, size: 20, view: {a: 9, b: 3}, rules: mine}
    do $put $tracked {theme: dark, size: 17, view: {a: 1, b: 3}}
    do $sync [pull]
    assert equal (open $tracked) {theme: dark, size: 20, view: {a: 9, b: 3}}

    # AGENTS.md: shared text plus this host's Plannotator block; hand edits are kept in a copy.
    let shared = ($repo | path join shared AGENTS.md)
    let agents = ($repo | path join pi agent AGENTS.md)
    let block = "<!-- plannotator-inbox:start v1 -->\nlocal rules\n<!-- plannotator-inbox:end -->"
    'shared one' | save $shared
    $"($block)\n\nold text\n" | save $agents
    do $sync [apply]
    assert equal (open --raw $agents) $"shared one\n\n($block)\n"
    assert str contains (open --raw $"($agents).bak") 'old text'
    assert equal (open --raw ($repo | path join codex AGENTS.md)) "shared one\n"
    rm $"($agents).bak"
    'shared two' | save --force $shared
    do $sync [apply]
    assert equal (open --raw $agents) $"shared two\n\n($block)\n"
    assert not ($"($agents).bak" | path exists)

    rm -r $root
    print 'dotfiles-sync: ok'
}
