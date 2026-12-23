#!/usr/bin/env -S nu --no-config-file
# Move an existing ~/.codex into the checkout, before Home Manager replaces it with a link.
# Usage: codex-home-migrate SOURCE TARGET. Does nothing once SOURCE is a link or absent.

# Revisions from before dotfiles/codex/.gitignore must not snapshot the credentials either. The
# tracked .gitignore takes precedence over this repository-local rule.
def protect [target: path] {
    let info = ($target | path dirname | path dirname | path join .git info)
    if not ($info | path dirname | path exists) { return }
    mkdir $info
    let file = ($info | path join exclude)
    let rule = "/dotfiles/codex/*"
    if not ($file | path exists) or $rule not-in (open --raw $file | lines) { $"\n($rule)\n" | save --append $file }
}

def main [source: path, target: path] {
    if ($source | path type) != "dir" { return }
    # The background server would otherwise keep writing into the directory while it moves.
    with-env {CODEX_HOME: $source} { ^codex app-server daemon stop | complete | ignore }

    let entries = (ls -a $source | get name | each {|p|
        let managed = ($p | path type) == "symlink" and ((^readlink $p) =~ '-home-manager-files/')
        {from: $p, name: ($p | path basename), managed: $managed}
    })
    let moving = ($entries | where not managed)
    mkdir $target
    protect $target

    # Check every destination before moving anything. A tracked config.toml from the checkout wins,
    # and the local one is kept beside it (ignored by .gitignore).
    let planned = ($moving | each {|e|
        let dest = ($target | path join $e.name)
        let dest = if $e.name == "config.toml" and ($dest | path exists) { $"($dest).before-link" } else { $dest }
        $e | insert to $dest
    })
    let clashes = ($planned | where ($it.to | path exists) | get to)
    if ($clashes | is-not-empty) {
        error make {msg: $"cannot move ($source): already present: ($clashes | str join ', ')"}
    }

    for e in ($entries | where managed) { rm $e.from }
    for e in $planned { ^mv -n $e.from $e.to }
    ^rmdir $source
    print $"moved ($source) into ($target)"
}
