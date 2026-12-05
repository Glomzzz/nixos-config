# regreet-session: the greeter's niri session. Runs ReGreet and quits this niri once ReGreet returns.
# A failing ReGreet is ignored, as the original script did. @regreet@ and @niri@ are filled in by Nix.

def main [] {
    try { ^"@regreet@" } catch { }
    ^"@niri@" msg action quit --skip-confirmation
}
