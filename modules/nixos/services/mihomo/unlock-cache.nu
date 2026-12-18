# mihomo-unlock: decrypts the node cache with the YubiKey into tmpfs, so the next Concord start
# can use it while the subscription is unreachable. The plaintext never touches the disk.
# @stateDir@ and @runDir@ are filled in by Nix.

def main [] {
    let state_dir = "@stateDir@"
    let run_dir = "@runDir@"
    let encrypted = ($state_dir | path join "nodes.gpg")
    let dest = ($run_dir | path join "unlocked-nodes.json")
    ^sudo install -d -m 0700 -o mihomo -g mihomo $run_dir
    # A pipeline reports only its last stage, so the status is gpg's. A failing sudo cat
    # leaves gpg with no input, and gpg fails too.
    let decrypted = (^sudo cat $encrypted | ^gpg --decrypt | complete)
    if $decrypted.exit_code != 0 {
        print -e "mihomo-unlock: decryption failed"
        exit $decrypted.exit_code
    }
    $decrypted.stdout | ^sudo install -m 0600 -o mihomo -g mihomo /dev/stdin $dest
    print "unlocked: run 'systemctl restart concord' to start from the cache"
}
