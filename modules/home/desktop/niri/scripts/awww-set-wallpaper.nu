# Sets the wallpaper once the awww daemon accepts connections. awww.service being started does not
# mean its socket is listening yet, so this retries for about five seconds. @awww@ and @wallpaper@
# are filled in by the Nix expression.
def main [] {
    for i in 1..50 {
        if ((^@awww@ query | complete | get exit_code) == 0) {
            ^@awww@ img @wallpaper@ --transition-type fade --transition-duration 1 --resize crop --filter Lanczos3
            return
        }
        sleep 0.1sec
    }
    print -e "awww-daemon did not become ready in time"
    exit 1
}
