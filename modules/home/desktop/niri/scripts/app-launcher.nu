# app-launcher: toggles Quickshell's Spotlight launcher when running (no args), otherwise falls back to
# fuzzel over the desktop entries without Steam game entries. The remaining entries are linked into a
# private staging directory, which XDG_DATA_HOME points at for fuzzel, so the games are hidden without
# touching the real applications directory. The Nix expression fills in @env@.
def --wrapped main [...args: string] {
    if ($args | is-empty) {
        let config = ($env.HOME | path join ".config/quickshell/shell.qml")
        let ipc = (^qs -p $config ipc call launcher toggle | complete)
        if $ipc.exit_code == 0 { exit 0 }
    }
    let data_home = (if (($env | get -o XDG_DATA_HOME | default "") != "") { $env.XDG_DATA_HOME } else { $"($env.HOME)/.local/share" })
    let runtime = (if (($env | get -o XDG_RUNTIME_DIR | default "") != "") { $env.XDG_RUNTIME_DIR } else { "/tmp" })
    let stage = (^mktemp -d $"($runtime)/app-launcher.XXXXXX" | str trim)
    let status = (try {
        stage-and-launch $data_home $stage $args
        0
    } catch {|e|
        print -e $e.msg
        1
    })
    ^rm -rf -- $stage
    exit $status
}

def stage-and-launch [data_home: string, stage: string, args: list<string>] {
    let apps = $"($data_home)/applications"
    ^mkdir -p $"($stage)/applications"
    # Icons are looked up under XDG_DATA_HOME as well, so keep them reachable.
    if ($"($data_home)/icons" | path type) == "dir" {
        ^ln -s -- $"($data_home)/icons" $"($stage)/icons"
    }
    if ($apps | path type) == "dir" {
        let entries = (^find -L $apps -name '*.desktop' | complete | get stdout | lines | where {|l| $l != "" })
        for entry in $entries {
            let steam = (try { (open --raw $entry) =~ '(?m)^Exec=.*(steam://rungameid/|steamapps/common/)' } catch { false })
            if $steam { continue }
            let rel = ($entry | str replace $"($apps)/" "")
            let target = $"($stage)/applications/($rel)"
            ^mkdir -p ($target | path dirname)
            ^ln -s -- $entry $target
        }
    }
    let prefix = $"--launch-prefix=@env@ XDG_DATA_HOME=($data_home)"
    let run = (with-env {XDG_DATA_HOME: $stage} { ^fuzzel $prefix ...$args | complete })
    if $run.exit_code != 0 { error make {msg: $"fuzzel exited with ($run.exit_code)"} }
}
