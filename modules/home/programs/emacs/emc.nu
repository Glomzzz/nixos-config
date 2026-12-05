#!@nu@ --no-config-file
# Managed client: prefer a blocking TTY, never spawn an unmanaged daemon.
# Used as EDITOR. It is declared --wrapped so that client flags (--eval, -c, -n) reach the
# client instead of being read as this script's own flags.

def is-exec [path: string]: nothing -> bool {
    $path != "" and ($path | path exists)
}

def resolve-client []: nothing -> string {
    let from_env = ($env | get -o EMACSCLIENT | default "")
    if (is-exec $from_env) { return $from_env }
    if (is-exec '@emacsclient@') { return '@emacsclient@' }
    let found = (try { which emacsclient | get 0.path } catch { "" })
    $found
}

# Runs the client with the caller's stdio and exits with its status. A process
# replacement (exec) is not available, so the exit status is passed on instead.
# The client's status is kept: do -i would report 0 for a failing client, so the external
# runs inside try, and the status it left in LAST_EXIT_CODE is passed on.
def run-client [client: string, argv: list<string>] {
    let code = (try { ^$client ...$argv; 0 } catch {
        let last = ($env.LAST_EXIT_CODE? | default 1)
        if $last == 0 { 1 } else { $last }
    })
    exit $code
}

def --wrapped main [...args: string] {
    let client = (resolve-client)
    if $client == "" {
        print -e "emc: emacsclient not found"
        exit 1
    }

    mut frontend = "tty"
    mut explicit = false
    mut skip = false
    mut no_wait = false
    for argument in $args {
        if $skip {
            $skip = false
            continue
        }
        if $argument == "--" {
            break
        } else if $argument in ["-s", "--socket-name", "-f", "--server-file", "-a", "--alternate-editor"] {
            $skip = true
        } else if $argument in ["-c", "--create-frame", "-r", "--reuse-frame"] {
            $frontend = "gui"
            $explicit = true
        } else if $argument in ["-d", "--display"] {
            $frontend = "gui"
            $explicit = true
            $skip = true
        } else if ($argument | str starts-with "--display=") {
            $frontend = "gui"
            $explicit = true
        } else if $argument in ["-t", "--tty"] {
            $frontend = "tty"
            $explicit = true
        } else if $argument in ["-e", "--eval"] {
            $frontend = "control"
            $explicit = true
            $skip = true
        } else if ($argument | str starts-with "--eval=") {
            $frontend = "control"
            $explicit = true
        } else if $argument in ["-n", "--no-wait"] {
            $no_wait = true
        } else if $argument in ["-h", "--help", "-V", "--version"] {
            run-client $client $args
        }
    }

    mut argv = $args
    if not $explicit {
        $argv = (["--tty"] | append $argv)
    }

    if $frontend == "tty" {
        if $no_wait {
            print -e "emc: TTY clients must wait; use --create-frame with --no-wait"
            exit 1
        }
        if not ((is-terminal --stdin) and (is-terminal --stdout)) {
            let display = ($env | get -o DISPLAY | default "")
            let wayland = ($env | get -o WAYLAND_DISPLAY | default "")
            if ($display + $wayland) == "" {
                print -e "emc: no terminal or desktop display; attach a TTY first"
                exit 1
            }
            # Desktop launches and GUI editor callers do not own a controlling TTY.
            # Wait for this Kitty window, so Git/sudoedit keep their blocking contract.
            # Closing this dedicated client window leaves the daemon/buffers alive.
            # Keep Kitty's running-program confirmation enabled in ordinary terminals.
            let self = $env.CURRENT_FILE
            let kitty_argv = $argv
            run-client '@kitty@' (["--class", "emacs-terminal", "--override", "confirm_os_window_close=0", $self] | append $kitty_argv)
        }
    }

    let no_spawn_editor = '@noSpawnEditor@'
    let systemctl = '@systemctl@'
    let probe = (try {
        ^$client --timeout=5 $"--alternate-editor=($no_spawn_editor)" --eval '(if (fboundp (quote emc/launcher-state)) (emc/launcher-state) (quote unverified))' | complete | get stdout | str trim
    } catch { "" })

    if $probe == "ok" {
    } else if $probe == "stale" {
        ^$systemctl --user reset-failed emacs.service | complete | ignore
        let restart = (^$systemctl --user restart emacs.service | complete)
        if $restart.exit_code != 0 {
            print -e "emc: failed to restart emacs.service"
            exit 1
        }
    } else {
        # An unanswered probe does not prove the daemon is safe to kill.
        let active = ((^$systemctl --user --quiet is-active emacs.service | complete | get exit_code) == 0)
        if $active {
            print -e "emc: active daemon could not be verified; refusing to restart it"
            exit 1
        }
        ^$systemctl --user reset-failed emacs.service | complete | ignore
        let start = (^$systemctl --user start emacs.service | complete)
        if $start.exit_code != 0 {
            print -e "emc: failed to start emacs.service"
            exit 1
        }
    }

    run-client $client ([$"--alternate-editor=($no_spawn_editor)"] | append $argv)
}
