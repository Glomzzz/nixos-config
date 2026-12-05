# steam-ui-scale: seeds Steam's saved desktop UI scale (1.5, the Niri output scale) into config.vdf, then
# starts Steam. Steam reads the value once at startup and writes it back on exit. @steam@ is filled in by Nix.

def xdg-data-home []: nothing -> string {
    let xdg = ($env | get -o XDG_DATA_HOME | default "")
    if $xdg != "" { $xdg } else { $"($env.HOME)/.local/share" }
}

# The config.vdf text with DesktopUIScale set: rewritten in place when present, added before the closing
# brace otherwise, or a new minimal file when there is no config yet.
def seeded-config [config: string, ui_scale: string]: nothing -> string {
    if (^test -s $config | complete | get exit_code) != 0 {
        return $"\"Accessibility\"\n{\n\t\"DesktopUIScale\"\t\t\"($ui_scale)\"\n}\n"
    }
    let original = (open --raw $config)
    if ($original | str contains '"DesktopUIScale"') {
        return ($original | str replace -a -r '("DesktopUIScale"[ \t]+)"[^"]*"' ('$1"' + $ui_scale + '"'))
    }
    # config.vdf keeps its top-level closing brace on the last line.
    let lines = ($original | lines)
    let block = ["\t\"Accessibility\"" "\t{" $"\t\t\"DesktopUIScale\"\t\t\"($ui_scale)\"" "\t}"]
    let body = (($lines | drop 1) ++ $block ++ [($lines | last)] | str join "\n")
    if ($original | str ends-with "\n") { $"($body)\n" } else { $body }
}

def main [...args: string] {
    let ui_scale = "1.5"
    let config = ((xdg-data-home) | path join "Steam" "config" "config.vdf")
    let config_dir = ($config | path dirname)
    ^mkdir -p $config_dir
    let tmp = (^mktemp $"--tmpdir=($config_dir)" .config.vdf.XXXXXX | str trim)
    try {
        seeded-config $config $ui_scale | save -f --raw $tmp
        ^mv -f $tmp $config
    } catch {|err|
        ^rm -f $tmp
        error make {msg: $err.msg}
    }
    ^"@steam@" ...$args
}
