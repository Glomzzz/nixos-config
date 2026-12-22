use @follow@ follow-inbox

def main [] {
    let label = 'org.nixos.plannotator-inbox'
    let target = $"gui/(^id -u | str trim)/($label)"
    follow-inbox launchd {||
        # An idle agent has PID "-". A missing label fails the lookup instead.
        let pid = (^launchctl list | from tsv | where Label == $label | get 0.PID)
        if $pid == '-' { 0 } else { $pid | into int }
    } {|| ^launchctl kickstart -k $target }
}
