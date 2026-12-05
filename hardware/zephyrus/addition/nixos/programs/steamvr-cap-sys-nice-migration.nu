# steamvr-cap-sys-nice-migration: activation step. Disables the units of the previous SteamVR capability
# grant before the new generation starts, so their path unit cannot reapply the capability during the switch.
# @systemctl@ is filled in by Nix. Failures are ignored, as the original "|| true" was.

def main [] {
    for unit in ["steamvr-cap-sys-nice.path" "steamvr-cap-sys-nice.service" "steamvr-cap-sys-nice.timer"] {
        ^"@systemctl@" disable --now $unit | complete | ignore
        ^"@systemctl@" reset-failed $unit | complete | ignore
    }
}
