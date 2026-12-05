#!/usr/bin/env -S nu --no-config-file
# Opt-in network smoke test. Never reads or writes the user's Emacs cache.

# Runs Emacs in batch mode with the site-lisp directories removed from load-path.
def emacs-batch [emacs: string, args: list<string>] {
    ^$emacs --batch -Q --eval '(setq load-path (seq-remove (lambda (path) (and path (or (string-suffix-p "/site-lisp" path) (string-match-p "/site-lisp/" path)))) load-path))' ...$args
}

def run-bootstrap [root: string, emacs: string, scratch: string] {
    let home = ($scratch | path join "home")
    let config_home = ($scratch | path join "config")
    let cache_home = ($scratch | path join "cache")
    let state_home = ($scratch | path join "state")
    for d in [$home $config_home $cache_home $state_home] { mkdir $d }
    let init = ($root | path join "init.el")
    let grammars = ((($env | get -o EMACS_TEST_INSTALL_GRAMMARS | default "0")) == "1")
    with-env {HOME: $home, XDG_CONFIG_HOME: $config_home, XDG_CACHE_HOME: $cache_home, XDG_STATE_HOME: $state_home, EMACSLOADPATH: "", EMC_TEST_CONFIG_DIR: $root} {
        cd $scratch
        emacs-batch $emacs ["-l" ($root | path join "scripts" "bootstrap.el")]
        # A second process must load normally without any installation or network calls.
        emacs-batch $emacs [
            "--eval" '(progn (require (quote package)) (require (quote package-vc)) (advice-add (quote package-vc-install) :before (lambda (&rest _) (error "Normal startup attempted VC package installation"))) (advice-add (quote package-install) :before (lambda (&rest _) (error "Normal startup attempted package installation"))) (advice-add (quote package-refresh-contents) :before (lambda (&rest _) (error "Normal startup attempted archive refresh"))))'
            "--eval" '(setq user-emacs-directory (file-name-as-directory (getenv "EMC_TEST_CONFIG_DIR")))'
            "-l" $init
            "--eval" '(progn (dolist (package packages/declared) (unless (package-installed-p package) (error "Missing declared package: %s" package))) (unless (and (file-readable-p package-quickstart-file) (file-readable-p custom-file)) (error "Bootstrap did not persist selection/quickstart")) (message "Cold bootstrap and offline startup passed"))'
        ]
        # Optional parser smoke coverage needs network access and C/C++ compilers.
        if $grammars {
            emacs-batch $emacs [
                "--eval" '(setq user-emacs-directory (file-name-as-directory (getenv "EMC_TEST_CONFIG_DIR")))'
                "-l" $init
                "--eval" '(progn (require (quote treesit-auto)) (setq treesit-auto-langs (quote (typescript tsx typst)) treesit-auto-install t) (treesit-auto-install-all) (dolist (language treesit-auto-langs) (unless (treesit-ready-p language t) (error "Grammar installation failed: %s" language))))'
            ]
            load-env {EMACS_TEST_REQUIRE_GRAMMARS: "1"}
        }
        emacs-batch $emacs ["-l" ($root | path join "tests" "run.el")]
    }
}

def main [] {
    let root = ($env.CURRENT_FILE | path dirname | path join ".." | path expand)
    let emacs = ($env | get -o EMACS | default "emacs")
    let scratch = (^mktemp -d | str trim)
    try {
        run-bootstrap $root $emacs $scratch
    } catch {|err|
        ^rm -rf $scratch
        print -e $err.msg
        exit 1
    }
    ^rm -rf $scratch
}
