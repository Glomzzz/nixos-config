#!/usr/bin/env -S nu --no-config-file
# Signs the unpushed commits of a jj revset, keeps their committer times, then moves the bookmark
# to the range head and pushes. Runs as jjsp (dotfiles/nushell/functions/jjsp.nu). With --presign it
# only signs: the jj git push wrapper (dotfiles/nushell/functions/jj.nu) calls it before the real push.
#
# jj refreshes the committer time on every rewrite, jj sign included. Each jj sign runs with JJ_TIMESTAMP
# set to that commit's own committer time. jj keeps author times on rewrite, except for a commit with an empty
# description, whose author time jj sets from JJ_TIMESTAMP. The commits to sign are the unpushed commits
# of the push set that are unsigned and authored by you (mine()), plus every commit above one of them (rewriting a
# parent drops the signature of its children). Each commit is signed after its ancestors, so it is signed once.
# Commits not authored by you are not signed and are pushed as they are. A signed commit that would rewrite one
# of them (a descendant of a target) stops the run before anything changes.
#
# Unpushed local commits above the push are rebased by the signing, so they are restored afterwards,
# ancestors first. The placeholder write takes the original author time and the message write the original
# committer time (see the restore loop). The result is checked: committer and author times, signature (must stay
# unsigned), tree and message must be as before. The working copy @ is not restored.
# Signed commits and commits that are not yours above the push stop the run before anything changes.
# Commits to push with an empty description are refused: jj does not push them, and signing would change their author time.
#
# REVSET goes to jj unchanged. Without --presign it must have exactly one head (the push tip) and must
# cover every commit the push would send, so a range such as 'master@origin..@-' works.
# Default: remote_bookmarks(remote=<remote>)..@-.
#
# Normal mode also stops before signing when the remote has no bookmarks, or when the local bookmark or
# its tracked remote copy is not an ancestor of the tip. Run jj git fetch first so the tracked remote
# copy is current. The push still checks the live remote, and if it is rejected the signatures stay in
# place. Uncommitted working-copy changes are left alone and are not pushed.
#
# --presign skips the bookmark and coverage checks and accepts several heads. It stops for the same
# rewritten foreign commits and signed commits as normal mode.
#
# Usage: jjsp [REVSET] [--bookmark master] [--remote origin] [--dry-run] [--no-push] [--yes]
#        jj-sign-push.nu [REVSET] --presign [--remote origin] [--dry-run]

def die [msg: string] {
    print -e $"jj-sign-push: ($msg)"
    exit 1
}

# Run jj with the given arguments; return stdout, die with stderr on failure.
def jj-out [args: list<string>] {
    let r = (^jj ...$args | complete)
    if $r.exit_code != 0 {
        die $"jj ($args | str join ' ') failed: ($r.stderr | str trim)"
    }
    $r.stdout
}

# Change IDs of a revset, in the order jj lists them.
def jj-changes [revset: string] {
    jj-out ['log' '-r' $revset '--no-graph' '-T' 'change_id ++ "\n"']
    | lines
    | where {|l| $l != '' }
}

# Commit ID of a change.
def commit-id [change: string] {
    jj-out ['log' '-r' $change '--no-graph' '-T' 'commit_id'] | str trim
}

# Committer time of a change, RFC 3339 with its offset.
def committer-ts [change: string] {
    jj-out ['log' '-r' $change '--no-graph' '-T' 'committer.timestamp().format("%Y-%m-%dT%H:%M:%S%:z")']
    | str trim
}

# Changes of a revset whose description is empty (its first line is blank).
def jj-undescribed [revset: string] {
    jj-out ['log' '-r' $revset '--no-graph' '-T' 'change_id ++ "\t" ++ description.first_line() ++ "\n"']
    | lines
    | where {|l| $l != '' }
    | parse "{change}\t{first}"
    | where {|r| ($r.first | str trim) == '' }
    | get change
}

# Author time of a change, same format.
def author-ts [change: string] {
    jj-out ['log' '-r' $change '--no-graph' '-T' 'author.timestamp().format("%Y-%m-%dT%H:%M:%S%:z")']
    | str trim
}

# Commit message as stored: everything after the header of the commit object.
def message-of [cid: string] {
    ^git cat-file -p $cid | complete | get stdout | split row "\n\n" | skip 1 | str join "\n\n"
}

# Tree ID of a commit.
def tree-of [cid: string] {
    ^git log -1 '--format=%T' $cid | complete | get stdout | str trim
}

# Signature status of a commit: G for good, N for none.
def sig-of [cid: string] {
    ^git log -1 '--format=%G?' $cid | complete | get stdout | str trim
}

def main [
    revset?: string                # jj revset, passed to jj unchanged
    --bookmark: string = "master"  # bookmark moved to the range head before pushing
    --remote: string = "origin"
    --presign                      # sign only, for the jj git push wrapper (see the header)
    --dry-run                      # print the plan, change nothing
    --no-push                      # sign only
    --yes                          # do not ask before signing and pushing
] {
    cd (jj-out ['root'] | str trim)

    let remotes = (jj-out ['git' 'remote' 'list'] | lines | each {|l| $l | split row ' ' | first })
    if not ($remote in $remotes) { die $"no git remote named ($remote)" }
    if (not $presign) and (jj-changes ('remote_bookmarks(remote=' + $remote + ')') | is-empty) {
        die $"($remote) has no bookmarks; push the first bookmark by hand"
    }

    let selection = if ($revset | is-empty) { 'remote_bookmarks(remote=' + $remote + ')..@-' } else { $revset }
    let heads = (jj-changes ('heads(' + $selection + ')'))
    if ($heads | is-empty) {
        print $"nothing to push: ($selection) selects no commits"
        return
    }
    if (not $presign) and (($heads | length) != 1) {
        die $"($selection) must have exactly one head, found ($heads | length)"
    }
    let tip_expr = ('(' + ($heads | str join '|') + ')')
    let pushset = ('(::' + $tip_expr + ') ~ ::remote_bookmarks(remote=' + $remote + ')')

    let unpushed = (jj-changes $pushset)
    if ($unpushed | is-empty) {
        print $"nothing to push: ($selection) is already on ($remote)"
        return
    }

    if not $presign {
        let uncovered = (jj-changes ('(' + $pushset + ') ~ (' + $selection + ')'))
        if ($uncovered | is-not-empty) {
            die $"($selection) leaves out commits the push would send: ($uncovered | str join ' '); start the range at what is already on ($remote)"
        }
    }

    # Commits not authored by you are pushed unsigned. Only the ones a signed commit would rewrite stop the run.
    let foreign = (jj-changes ('(' + $pushset + ') ~ mine()'))

    # Targets: unsigned commits of the push set authored by you, and every commit of the set above one of them.
    let unsigned = (jj-changes ('(' + $pushset + ') & mine() & ~signed()'))
    let targets = if ($unsigned | is-empty) {
        []
    } else {
        jj-changes ('(' + $pushset + ') & ((' + ($unsigned | str join '|') + ')::)')
    }
    let rewritten_foreign = if ($targets | is-empty) {
        []
    } else {
        jj-changes ('(' + ($targets | str join '|') + ') ~ mine()')
    }
    if ($rewritten_foreign | is-not-empty) {
        die $"signing would rewrite commits not authored by you: ($rewritten_foreign | str join ' '); nothing changed"
    }
    # Ancestors first: a commit's rank is its number of ancestors inside the push set.
    let ordered = ($targets | each {|c|
        let n = (jj-changes ('(::' + $c + ') & (' + $pushset + ')') | length)
        {change: $c, n: $n}
    } | sort-by n | get change)
    let plan = ($ordered | each {|c| {change: $c, ts: (committer-ts $c)} })

    let blank = (jj-undescribed $pushset)
    if ($blank | is-not-empty) {
        die $"commits to push have an empty description: jj does not push them, and signing would change their author time. Describe them first: ($blank | str join ' ')"
    }

    # Unpushed commits above the targets: the signing rebases them, so each one is restored afterwards.
    let restore = if ($plan | is-empty) {
        []
    } else {
        let above = (jj-changes ('((' + ($plan.change | str join '|') + ')::) ~ (' + $pushset + ') ~ @'))
        if ($above | is-empty) {
            []
        } else {
            let above_expr = ('(' + ($above | str join '|') + ')')
            let foreign_above = (jj-changes ($above_expr + ' ~ mine()'))
            if ($foreign_above | is-not-empty) {
                die $"unpushed commits above the push not authored by you would be rewritten: ($foreign_above | str join ' ')"
            }
            let signed_above = (jj-changes ($above_expr + ' & signed()'))
            if ($signed_above | is-not-empty) {
                die $"signed commits above the push would lose their signature: ($signed_above | str join ' ')"
            }
            # Ancestors first, as for the targets.
            $above | each {|c|
                let cid = (commit-id $c)
                let n = (jj-changes ('(::' + $c + ') & ' + $above_expr) | length)
                {change: $c, n: $n, committer: (committer-ts $c), author: (author-ts $c), tree: (tree-of $cid), msg: (message-of $cid)}
            } | sort-by n
        }
    }

    if not $presign {
        let has_local = (jj-out ['bookmark' 'list' $bookmark] | lines | any {|l| $l | str starts-with ($bookmark + ': ') })
        if $has_local and (jj-changes ($bookmark + ' & ::' + $tip_expr) | is-empty) {
            die $"bookmark ($bookmark) is not an ancestor of the tip; refusing a non-fast-forward move"
        }
        let remote_off_tip = (jj-changes ('present(' + $bookmark + '@' + $remote + ') ~ ::' + $tip_expr))
        if ($remote_off_tip | is-not-empty) {
            die $"($remote)/($bookmark) is not an ancestor of the tip; fetch, then rebase onto it before pushing"
        }
    }

    let what = if $presign { 'presign' } else { 'range ' + $selection }
    print $"($what): ($unpushed | length) unpushed, ($plan | length) to sign, ($restore | length) to restore"
    for t in $plan { print $"  sign ($t.change | str substring 0..7) committer ($t.ts)" }
    if ($foreign | is-not-empty) {
        print $"  left unsigned, not yours: ($foreign | each {|c| $c | str substring 0..7 } | str join ' ')"
    }
    for r in $restore { print $"  restore ($r.change | str substring 0..7) committer ($r.committer)" }
    if not $presign {
        if not ((jj-out ['status']) | str contains 'The working copy has no changes.') {
            print 'note: uncommitted working-copy changes are not pushed'
        }
    }

    if $dry_run { print 'dry run: nothing changed'; return }

    if (not $presign) and (not $yes) {
        if not (is-terminal --stdin) { die 'no terminal to confirm on; pass --yes to skip the prompt, or --dry-run to look first' }
        let prompt = ('Sign ' + ($plan | length | into string) + ' commit(s) and push ' + $bookmark + ' to ' + $remote + '? [y/N] ')
        let answer = (input $prompt | str lowercase | str trim)
        if $answer != 'y' { print 'aborted: nothing changed'; return }
    }

    for t in $plan {
        let r = (with-env {JJ_TIMESTAMP: $t.ts} { ^jj sign -r $t.change | complete })
        if $r.exit_code != 0 { die $"jj sign ($t.change) failed: ($r.stderr | str trim)" }
        print $"signed ($t.change | str substring 0..7)"
    }

    for t in $plan {
        let cid = (commit-id $t.change)
        let ts = (committer-ts $t.change)
        let sig = (sig-of $cid)
        if $ts != $t.ts or $sig != 'G' {
            die $"check failed for ($t.change): committer ($ts), expected ($t.ts), signature '($sig)'"
        }
    }

    for r in $restore {
        # Placeholder message, then the original one. jj sets the author time of a rewritten commit with an empty
        # description from JJ_TIMESTAMP, so the first write takes the original author time and the second the
        # original committer time. Both use signing.behavior drop: under own or force, jj would sign the restored commit.
        let step1 = (with-env {JJ_TIMESTAMP: $r.author} { ^jj --config 'signing.behavior="drop"' describe -r $r.change -m 'tmp' | complete })
        if $step1.exit_code != 0 { die $"restore ($r.change | str substring 0..7) failed: ($step1.stderr | str trim)" }
        let step2 = (with-env {JJ_TIMESTAMP: $r.committer} { $r.msg | ^jj --config 'signing.behavior="drop"' describe -r $r.change --stdin | complete })
        if $step2.exit_code != 0 { die $"restore ($r.change | str substring 0..7) failed after the placeholder, so its message is 'tmp' until fixed: ($step2.stderr | str trim)" }
        let cid = (commit-id $r.change)
        let got = {committer: (committer-ts $r.change), author: (author-ts $r.change), sig: (sig-of $cid), tree: (tree-of $cid), msg: (message-of $cid)}
        if ($got.committer != $r.committer) or ($got.author != $r.author) or ($got.sig != 'N') or ($got.tree != $r.tree) or ($got.msg != $r.msg) {
            die $"restore ($r.change | str substring 0..7) did not come back exactly: committer ($got.committer), author ($got.author), signature ($got.sig), tree same ($got.tree == $r.tree), message same ($got.msg == $r.msg)"
        }
        print $"restored ($r.change | str substring 0..7)"
    }

    if $presign { print 'presign done'; return }
    if $no_push { print 'push skipped (--no-push)'; return }

    let tip = ($heads | first)
    jj-out ['bookmark' 'set' $bookmark '-r' $tip] | ignore
    jj-out ['git' 'push' '--remote' $remote '--bookmark' $bookmark] | ignore

    let want = (commit-id $tip)
    let got = (^git rev-parse ('refs/remotes/' + $remote + '/' + $bookmark) | complete | get stdout | str trim)
    if $got != $want { die $"($remote)/($bookmark) is at ($got), expected ($want)" }
    print $"pushed ($bookmark) to ($remote) at ($want | str substring 0..7)"
}
