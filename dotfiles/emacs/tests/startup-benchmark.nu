#!/usr/bin/env -S nu --no-config-file
# Wall-clock startup samples for the configuration, one fresh Emacs per sample.
# Usage: nu --no-config-file tests/startup-benchmark.nu [runs]     (default 7, minimum 1)
# Each sample uses tests/startup-profile.el, so temporary state is used and the user's recentf/history
# files are not written. Compare before and after on the same machine, Emacs build, and package set;
# record the Git revision beside it.

def fixed1 [value: float]: nothing -> string {
    ^printf "%.1f" $value | str trim
}

def main [runs?: string] {
    let count = ($runs | default "7")
    if (not ($count =~ '^[0-9]+$')) or (($count | into int) == 0) {
        print -e "runs must be a positive integer"
        exit 1
    }
    let n_runs = ($count | into int)
    let emacs = ($env | get -o EMACS | default "emacs")
    let root = ($env.CURRENT_FILE | path dirname | path join ".." | path expand)
    let profile = ($root | path join "tests" "startup-profile.el")

    mut samples = []
    for _ in 1..$n_runs {
        let r = (^$emacs --batch -Q -l $profile | complete)
        let hits = (($r.stdout + $r.stderr) | lines | where {|l| $l starts-with "startup-profile-total-ms " } | each {|l| $l | str replace "startup-profile-total-ms " "" | into float })
        $samples = ($samples ++ $hits)
    }
    if ($samples | is-empty) {
        print -e $"no samples: check ($root) and emacs"
        exit 1
    }
    let sorted = ($samples | sort)
    let n = ($sorted | length)
    let median = ($sorted | get ((($n + 1) / 2 | math floor | into int) - 1))
    print $"startup samples=($n) min=(fixed1 ($sorted | first))ms median=(fixed1 $median)ms max=(fixed1 ($sorted | last))ms"
}
