# prepare-root-snapshots: creates the private /.snapshots Btrfs subvolume when it is missing. It never
# replaces a directory and never follows a symlink.

def main [] {
    if (^test -L /.snapshots | complete | get exit_code) == 0 {
        print -e "Refusing to use a symlink as /.snapshots"
        exit 1
    }
    if ("/.snapshots" | path exists) {
        let shown = (^btrfs subvolume show /.snapshots | complete)
        if $shown.exit_code != 0 {
            print -e $shown.stderr
            exit $shown.exit_code
        }
    } else {
        ^btrfs subvolume create /.snapshots
    }
    ^chmod 700 /.snapshots
}
