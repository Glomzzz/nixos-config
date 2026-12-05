#!/usr/bin/env -S nu --no-config-file
# The one entry point for locking the session. swayidle's lock and before-sleep events, the 300-second idle timeout,
# Mod+Escape, and the lid switch (through swayidle's lock event) all run this. The @swaylock@ path is filled in by Nix.
# The saved-PIN reset for the PIN service goes here once that service exists.
def main [] {
    ^@swaylock@ -f
}
