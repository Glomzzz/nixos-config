#!@nu@ --no-config-file
# Open Majutsu in a blocking terminal client of the managed Emacs daemon.
# Emacsclient supplies its cwd as default-directory, including for --eval. Keep --tty after --eval so emc
# also applies its TTY/Kitty handoff policy.
def main [directory?: string] {
    if $directory == "-h" or $directory == "--help" {
        print "Usage: majj [DIRECTORY]"
        exit 0
    }
    if $directory != null {
        cd $directory
    }
    ^'@emc@' --eval '(progn (require (quote majutsu)) (majutsu-log default-directory) (delete-other-windows))' --tty --suppress-output
}
