# home-manager-backup PATH: moves a file that Home Manager would overwrite into a timestamped backup directory
# under the state directory. Only paths inside HOME are accepted. Directories made here are private (0700),
# as the original umask 077 made them.

def main [target?: string] {
    let home = $env.HOME
    let path = ($target | default "")
    if not ($path | str starts-with $"($home)/") {
        print -e $"Refusing to back up a path outside HOME: ($path)"
        exit 1
    }
    let relative = ($path | str replace $"($home)/" "")
    let state = ($env | get -o XDG_STATE_HOME | default "")
    let state_home = (if $state != "" { $state } else { $"($home)/.local/state" })
    let hm_dir = ($state_home | path join "home-manager")
    let root = ($hm_dir | path join "backups")
    if not ($root | path exists) {
        ^mkdir -p $root
        ^chmod 700 $hm_dir $root
    }
    let stamp = (date now | date to-timezone UTC | format date "%Y%m%dT%H%M%SZ")
    let backup_dir = (^mktemp -d $"($root)/($stamp).XXXXXX" | str trim)
    let destination = ($backup_dir | path join $relative)
    mut current = $backup_dir
    for part in ($relative | path dirname | path split | where {|p| ($p != ".") and ($p != "") }) {
        $current = ($current | path join $part)
        if not ($current | path exists) {
            ^mkdir $current
            ^chmod 700 $current
        }
    }
    ^mv -- $path $destination
    print -e $"Home Manager backup: ($destination)"
}
