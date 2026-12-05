# steamvr-clear-cap-sys-nice: removes the CAP_SYS_NICE file capability that Steam restores when it updates
# the user-owned SteamVR compositor launcher. @launcher@, @getcap@ and @setcap@ are filled in by Nix.

def main [] {
    let launcher = "@launcher@"
    let current = (^"@getcap@" $launcher | complete | get stdout)
    if ($current | str contains "cap_sys_nice") {
        ^"@setcap@" -r $launcher
    }
}
