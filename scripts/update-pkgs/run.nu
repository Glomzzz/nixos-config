#!/usr/bin/env -S nu --no-config-file
# Check or update the pinned packages declared in a repository's pkgs/ overlay.
#
#   run.nu [-C REPO] check [PKG...]   report newer versions; REPO is not modified
#   run.nu [-C REPO] update PKG...    rewrite version and hash in REPO, then build
#
# check exits 0 when nothing is newer, 10 when an update exists, 1 on error.
# Nothing is committed, pushed, or deployed: review the diff and commit by hand.
# REPO must be a jj repository colocated with git: check works in a temporary colocated jj workspace, and Nix
# reads that workspace as a git worktree (git+file).

# Packages nix-update can handle directly: `update` rewrites them, builds them and gates them.
# cherry-studio, cockpit-tools: the export is a symlinkJoin, so the package passes pname, version and src through
# passthru, which is where nix-update looks.
# chinese-word-segmentation: upstream has no tags, so version-of asks for the branch head.
const AUTO = ["bun", "codex", "ix", "phono-core", "mandible", "phono-fcitx5-addon", "plannotator", "cloudflare-warp", "cloudflared", "clipferry", "cherry-studio", "cockpit-tools", "chinese-word-segmentation", "phonedriver"]
# Packages that only an adapter (scripts/update-pkgs/adapters) can check. The adapter reports; `update` does not
# apply it, so the package file is edited by hand.
# concord-proxy, concord-tsnet: the version is the release tag with its + written as a dot, and the source is in
# concord-proxy/src.nix, which nix-update cannot edit (adapters/concord-proxy.nu).
# fff-emacs-helper: its rev must change together with the Emacs package that speaks its protocol (adapters/rev-pins.nu).
# zotero: built from a main commit, with several hashes to refresh by hand (adapters/rev-pins.nu).
# ffmpeg91: pinned to the 9.1 source tarball, with its hashes in pkgs/by-name/ffmpeg91/package.nix (adapters/ffmpeg.nu).
# ffmpeg-prebuilt: darwin-only release binaries, so the Linux host that runs the checks cannot evaluate the package
# (adapters/ffmpeg.nu).
# antigravity-cli: the version is a `latest` pointer and the tarball hash is a vendor sha512 (adapters/antigravity-cli.nu).
# antigravity-hub: the Linux manifest identifies the build but hashes the AppImage, not the tarball we use.
# phono-dict-base, phono-model: pinned from HuggingFace's afirelily/Phono-P2C channels/stable.json, and their
# encoding_id must stay aligned with phono-core (adapters/phono-p2c.nu).
const ADAPTED = ["antigravity-cli", "antigravity-hub", "concord-proxy", "concord-tsnet", "fff-emacs-helper", "ffmpeg91", "ffmpeg-prebuilt", "phono-dict-base", "phono-model", "zotero"]
# Wrappers that only add a desktop entry to another package and carry no pin of their own.
const WRAPPERS = ["cherry-studio-with-desktop"]

def is-dir [path: string]: nothing -> bool {
    ($path | path exists) and (($path | path type) == "dir")
}

def last-or [items: list<string>, fallback: string]: nothing -> string {
    if ($items | is-empty) { $fallback } else { $items | last }
}

# Repo-relative declaration of a package: its pkgs/by-name/NAME directory, else a directory with default.nix, else a
# single file (the layout of repositories that have not moved to by-name). The directory form lets a revert or a diff
# cover a package's patches and lock files too.
def pkg-path [repo: string, pkg: string]: nothing -> string {
    if (is-dir $"($repo)/pkgs/by-name/($pkg)") { $"pkgs/by-name/($pkg)" } else if (is-dir $"($repo)/pkgs/($pkg)") { $"pkgs/($pkg)" } else { $"pkgs/($pkg).nix" }
}

# The file nix-update edits inside a checkout for a package.
def pkg-ovr [checkout: string, pkg: string]: nothing -> string {
    if (is-dir $"($checkout)/pkgs/by-name/($pkg)") {
        $"($checkout)/pkgs/by-name/($pkg)/package.nix"
    } else if (is-dir $"($checkout)/pkgs/($pkg)") {
        $"($checkout)/pkgs/($pkg)/default.nix"
    } else {
        $"($checkout)/pkgs/($pkg).nix"
    }
}

def flags-of [pkg: string]: nothing -> list<string> {
    match $pkg {
        "bun" => ["-vr", "bun-v(.*)"],
        "plannotator" => ["--custom-dep", "pasteSrc"],
        _ => [],
    }
}

# The version nix-update is asked for. "stable" makes it read the source's own releases; cloudflare-warp ships
# from Cloudflare's apt repository, which nix-update cannot read, so its newest GA version comes from the package
# index there. An empty string means the index could not be read. pi-lsp follows its branch (its version is
# 0.1.0-unstable-DATE and its passthru.updateScript asks for the branch), so a release tag would be a false update.
def version-of [pkg: string]: nothing -> string {
    match $pkg {
        "cloudflare-warp" => (latest-apt-version "https://pkg.cloudflareclient.com/dists/noble/main/binary-amd64/Packages"),
        # The ten entries in GitHub's Atom feed can all be Codex alphas. Ask for the stable release directly.
        "codex" => {
            let release = (^timeout 60 curl -sSfL https://api.github.com/repos/openai/codex/releases/latest | complete)
            if $release.exit_code != 0 { return "" }
            let tag = (try { $release.stdout | from json | get tag_name } catch { "" })
            if $tag !~ '^rust-v[0-9]+[.][0-9]+[.][0-9]+$' { return "" }
            $tag | str replace 'rust-v' ''
        },
        "pi-lsp" | "chinese-word-segmentation" => "branch",
        _ => "stable",
    }
}

# The highest Version: field of a Debian package index, compared field by field as numbers.
def latest-apt-version [url: string]: nothing -> string {
    let fetch = (^timeout 60 curl -sSfL $url | complete)
    if $fetch.exit_code != 0 { return "" }
    let versions = ($fetch.stdout | lines | where {|l| $l starts-with "Version: " } | each {|l| $l | str replace "Version: " "" | str trim } | uniq)
    if ($versions | is-empty) { return "" }
    $versions | sort-by {|v| $v | split row "." | each {|n| $n | fill -a right -c "0" -w 8 } | str join "." } | last
}

# Platforms, besides x86_64-linux, whose source hash a package pins separately (passthru.sources).
# nix-update rewrites only the hash of the platform it runs on; refresh-other-systems does the rest.
def other-systems [pkg: string]: nothing -> list<string> {
    match $pkg {
        "antigravity-cli" | "bun" | "codex" | "plannotator" => ["aarch64-darwin"],
        _ => [],
    }
}

# Prefetches each other platform's source at the new version and replaces its old hash in the package
# file. The fetch is a plain download, so it runs here without a macOS builder. Returns a complete-style
# record.
def refresh-other-systems [repo: string, pkg: string, here: string]: nothing -> record {
    let file = (pkg-ovr $repo $pkg)
    for sys in (other-systems $pkg) {
        let info = (with-env {UPDATE_REPO: $repo, UPDATE_PKG: $pkg, UPDATE_SYSTEM: $sys} {
            ^nix eval --impure --raw --expr $"import ($here)/source-info.nix {}" | complete
        })
        if $info.exit_code != 0 {
            return {exit_code: 1, stdout: "", stderr: $"($sys): ($info.stderr)"}
        }
        let src = ($info.stdout | from json)
        let hash_type = ($src.hash | split row "-" | first)
        let fetched = (^nix store prefetch-file --json --hash-type $hash_type $src.url | complete)
        if $fetched.exit_code != 0 {
            return {exit_code: 1, stdout: "", stderr: $"($sys): ($fetched.stderr)"}
        }
        let new = ($fetched.stdout | from json | get hash)
        if $new != $src.hash {
            let body = (open --raw $file)
            let count = ($body | split row $src.hash | length) - 1
            if $count != 1 {
                return {exit_code: 1, stdout: "", stderr: $"($sys): expected one occurrence of ($src.hash) in ($file), found ($count)"}
            }
            $body | str replace $src.hash $new | save -f $file
        }
    }
    {exit_code: 0, stdout: "", stderr: ""}
}

# Realises a package's source in the store first. nix-update evaluates the package with its custom deps, and
# a custom dep such as plannotator's pasteSrc is read from the package's own source, which must be valid before
# nix-update runs.
def realise-src [checkout: string, pkg: string, here: string]: nothing -> record {
    let drv = (with-env {UPDATE_REPO: $checkout, UPDATE_PKG: $pkg} {
        ^nix eval --impure --raw --expr $"import ($here)/source-drv.nix {}" | complete
    })
    if ($drv.exit_code != 0) or (($drv.stdout | str trim) == "") {
        $drv
    } else {
        ^nix-store --realise ($drv.stdout | str trim) | complete
    }
}

# Runs nix-update inside a checkout. The complete record carries the status and both output streams.
def nix-update [checkout: string, pkg: string, here: string]: nothing -> record {
    let ovr = (pkg-ovr $checkout $pkg)
    let flags = (flags-of $pkg)
    let version = (version-of $pkg)
    if $version == "" {
        return {exit_code: 1, stdout: "", stderr: $"error: cannot read the latest ($pkg) version"}
    }
    let nix_file = $"($here)/default.nix"
    let realised = (realise-src $checkout $pkg $here)
    if $realised.exit_code != 0 {
        $realised
    } else {
        with-env {UPDATE_REPO: $checkout} {
            cd $checkout
            ^nix shell nixpkgs#nix-update -c nix-update --option pure-eval false -f $nix_file $pkg --version $version ...$flags --override-filename $ovr | complete
        }
    }
}

# The jj fileset for a repo-relative file or directory, independent of the current directory.
def root-set [file: string]: nothing -> string {
    $'root:"($file)"'
}

# Restores a package file or directory in the working copy to its last committed content (@-).
def revert-file [repo: string, file: string] {
    ^jj -R $repo restore --quiet (root-set $file)
}

# Removes a temporary workspace: its working-copy commit is abandoned, then the workspace is forgotten, which
# also removes its git worktree entry. The directory itself is deleted by the caller.
def drop-workspace [repo: string, name: string] {
    ^jj -R $repo abandon --quiet $"($name)@"
    ^jj -R $repo workspace forget --quiet $name
}

# The last lines of the build log named by an error such as "Cannot build '/nix/store/...drv'": the cause (a Go version
# that is too old, a hash mismatch) is in that log, not in the error line. Empty when the line names no derivation.
def build-log-tail [msg: string]: nothing -> list<string> {
    let drvs = ($msg | split row "'" | where {|s| ($s | str starts-with "/nix/store/") and ($s | str ends-with ".drv") })
    if ($drvs | is-empty) { return [] }
    let log = (^nix log ($drvs | first) | complete)
    if $log.exit_code != 0 { return [] }
    $log.stdout
    | lines
    | where {|l| (($l | str trim) != "") and not ($l | str starts-with "@nix") and not ($l | str starts-with "got build log") and not ($l | str starts-with "Running phase") }
    | last 3
}

# Checks one package in a temporary jj workspace at the last commit (@-), so the repository's own working
# copy is not changed. Returns 0, 10 or 1.
def check-one [repo: string, pkg: string, here: string]: nothing -> int {
    let tmp = (^mktemp -d | str trim)
    let clone = $"($tmp)/r"
    let name = $"update-pkgs-($tmp | path basename)"
    ^jj -R $repo workspace add --quiet --colocate --name $name -r "@-" $clone
    let res = (nix-update $clone $pkg $here)
    let code = if $res.exit_code == 0 {
        let line = (last-or ($res.stdout | lines | where {|l| $l starts-with "Update " }) "")
        let changed = ((^jj -R $clone diff --name-only | str trim) != "")
        if $changed {
            let text = (if $line == "" { "file changed" } else { $line })
            print $"($pkg): ($text)"
            10
        } else {
            print $"($pkg): up to date"
            0
        }
    } else {
        let combined = ($res.stdout + $res.stderr | lines)
        let msg = (last-or ($combined | where {|l| $l =~ 'UpdateError|rror:' }) "see nix-update output")
        print $"($pkg): ERROR ($msg)"
        for l in (build-log-tail $msg) { print $"  ($l)" }
        1
    }
    drop-workspace $repo $name
    ^rm -rf $tmp
    $code
}

# Evaluates a package for aarch64-darwin. Returns the complete record; stdout is "unsupported" when the
# package does not support macOS.
def darwin-eval [repo: string, pkg: string, here: string]: nothing -> record {
    with-env {UPDATE_REPO: $repo, UPDATE_PKG: $pkg} {
        ^nix eval --impure --raw --expr $"import ($here)/darwin-eval.nix {}" | complete
    }
}

# Rewrites one package in the repository, then builds it, runs its gate, and evaluates it for
# aarch64-darwin when it supports macOS. Reverts the file on failure.
def update-one [repo: string, pkg: string, here: string] {
    let file = (pkg-path $repo $pkg)
    let dirty = (^jj -R $repo diff --name-only (root-set $file) | complete | get stdout | str trim)
    if $dirty != "" {
        print $"($pkg): ($file) has uncommitted changes; skipped"
        return
    }
    let upd = (nix-update $repo $pkg $here)
    if $upd.exit_code != 0 {
        print $"($pkg): nix-update failed; ($file) reverted"
        print ($upd.stderr | str trim | lines | last 10 | str join (char nl))
        revert-file $repo $file
        return
    }
    let others = (refresh-other-systems $repo $pkg $here)
    if $others.exit_code != 0 {
        print $"($pkg): refreshing other platforms' hashes failed; ($file) reverted"
        print ($others.stderr | str trim | lines | last 10 | str join (char nl))
        revert-file $repo $file
        return
    }
    let built = (with-env {UPDATE_REPO: $repo} { ^nix build --option pure-eval false --no-link -f $"($here)/default.nix" $pkg | complete })
    if $built.exit_code != 0 {
        print $"($pkg): build failed; ($file) reverted"
        revert-file $repo $file
        return
    }
    let gate = $"($here)/gates/($pkg).nu"
    if ($gate | path exists) {
        let passed = (try { ^$gate $repo; true } catch { false })
        if not $passed {
            print $"($pkg): gate failed; ($file) reverted"
            revert-file $repo $file
            return
        }
    }
    let darwin = (darwin-eval $repo $pkg $here)
    if $darwin.exit_code != 0 {
        print $"($pkg): aarch64-darwin evaluation failed; ($file) reverted"
        print ($darwin.stderr | str trim | lines | where {|l| $l =~ 'error' } | last 5 | str join (char nl))
        revert-file $repo $file
        return
    }
    if ($darwin.stdout | str trim) == "unsupported" {
        print $"($pkg): built and gated; no macOS support"
    } else {
        print $"($pkg): built and gated; aarch64-darwin evaluates"
    }
    ^jj -R $repo diff --stat (root-set $file)
}

# Lists packages the target overlay adds that the fixed lists do not name, and checks them.
def check-discovered [repo: string, here: string]: nothing -> list<int> {
    let res = (with-env {UPDATE_REPO: $repo} { ^nix eval --impure --raw --expr $"import ($here)/discover.nix {}" | complete })
    if $res.exit_code != 0 {
        let err = (last-or (($res.stdout + $res.stderr) | lines | where {|l| $l =~ 'error' }) "")
        print -e $err
        return [1]
    }
    # name<TAB>pkgs/file, with the store prefix and the :line suffix removed from the position.
    let rows = ($res.stdout | lines | each {|l|
        let cols = ($l | split row "\t")
        if ($cols | length) == 2 {
            [($cols | get 0), (($cols | get 1) | str replace -r '^/nix/store/[^/]+/' '' | str replace -r ':[0-9]+$' '')]
        } else {
            []
        }
    } | where {|r| (($r | length) == 2) and (($r | get 1) | str starts-with "pkgs/") })
    let fixed = ($AUTO | append $ADAPTED | append $WRAPPERS)
    mut statuses = []
    for r in $rows {
        let name = ($r | get 0)
        let file = ($r | get 1)
        if $name == "" { continue }
        if ($fixed | any {|p| $p == $name }) { continue }
        print $"discovered: ($name) -> ($file)"
        let target_adapters = [$"($repo)/update-pkgs/adapters/($name).nu", $"($repo)/update-pkgs/adapters/($name).sh"]
        let has_adapter = ((($"($here)/adapters/($name).nu" | path exists)) or ($target_adapters | any {|a| $a | path exists }))
        let body = (try { open --raw $"($repo)/($file)" } catch { "" })
        if $has_adapter {
            print $"($name): checked by its adapter"
        } else if ($body | str contains "requireFile") {
            print ($name + ": not automated (requireFile; the file must be added to the store)")
        } else if ($body | str contains "github.com") {
            $statuses = ($statuses | append (check-one $repo $name $here))
        } else {
            print ($name + ": not automated (no GitHub source)")
        }
    }
    $statuses
}

# Runs every adapter in nixos-config, then the target repository's own, with the repository as argument.
def run-adapters [repo: string, here: string]: nothing -> list<int> {
    let target = $"($repo)/update-pkgs/adapters"
    let target_adapters = if (is-dir $target) { (glob $"($target)/*.nu") ++ (glob $"($target)/*.sh") } else { [] }
    let found = ((glob $"($here)/adapters/*.nu") ++ $target_adapters | sort)
    mut statuses = []
    for a in $found {
        let r = (^$a $repo | complete)
        let out = (($r.stdout + $r.stderr) | str trim --right)
        if $r.exit_code == 0 {
            if $out != "" { print $out }
        } else if $r.exit_code == 10 {
            print $out
            $statuses = ($statuses | append 10)
        } else {
            print $"(($a | path basename)) ERROR: ($out)"
            $statuses = ($statuses | append 1)
        }
    }
    $statuses
}

def exit-with [statuses: list<int>] {
    if ($statuses | any {|s| $s == 1 }) { exit 1 }
    if ($statuses | any {|s| $s == 10 }) { exit 10 }
    exit 0
}

def main [--repo (-C): string = "", mode?: string, ...pkgs: string] {
    let repo_dir = (if $repo == "" { $env.PWD } else { $repo | path expand })
    let here = ($env.CURRENT_FILE | path dirname)
    if not ($"($repo_dir)/pkgs/default.nix" | path exists) {
        print -e ("not a package repository (no pkgs/default.nix): " + $repo_dir)
        exit 2
    }
    if (^jj -R $repo_dir root | complete | get exit_code) != 0 {
        print -e ("not a jj repository: " + $repo_dir)
        exit 2
    }
    match $mode {
        "check" => {
            mut statuses = []
            if ($pkgs | is-empty) {
                for p in $AUTO {
                    if ($"($repo_dir)/(pkg-path $repo_dir $p)" | path exists) {
                        $statuses = ($statuses | append (check-one $repo_dir $p $here))
                    }
                }
                $statuses = ($statuses | append (check-discovered $repo_dir $here))
            } else {
                for p in $pkgs {
                    # An adapter-only package is checked by its adapter in run-adapters below. nix-update reads a
                    # source it does not know as an error or reports a false update.
                    if ($p in $ADAPTED) { continue }
                    $statuses = ($statuses | append (check-one $repo_dir $p $here))
                }
            }
            print ("checked by adapters only, edited by hand: " + ($ADAPTED | str join " "))
            $statuses = ($statuses | append (run-adapters $repo_dir $here))
            exit-with $statuses
        }
        "update" => {
            if ($pkgs | is-empty) {
                print -e "update needs one or more package names"
                exit 2
            }
            for p in $pkgs { update-one $repo_dir $p $here }
            exit 0
        }
        _ => {
            print -e "usage: run.nu [-C REPO] check|update [PKG...]"
            exit 2
        }
    }
}
