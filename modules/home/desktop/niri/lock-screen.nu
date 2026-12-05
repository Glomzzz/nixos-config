#!/usr/bin/env -S nu --no-config-file
# The one entry point for locking the session. swayidle's lock and before-sleep events, the 300-second idle timeout,
# Mod+Escape, and the lid switch (through swayidle's lock event) all run this. The @swaylock@, @relay@ and @systemctl@
# paths are filled in by Nix.
# Before the screen locks, the saved card PIN is reset, so the first PIN request after unlocking is typed by hand.
# If the PIN service does not answer the reset, it is restarted. The screen locks in either case.
def main [] {
    let reset = (^timeout 2 @relay@ reset | complete)
    if $reset.exit_code != 0 {
        ^@systemctl@ --user restart yubikey-pin-relay.service | complete | ignore
    }
    ^@swaylock@ -f
}
