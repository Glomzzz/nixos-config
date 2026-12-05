# maintenance-failure-alert UNIT: prints the failure, and sends a desktop notification when the
# user's session bus is up. @runtime@ is filled in by Nix.

def main [unit: string] {
    print $"Maintenance failed: ($unit); inspect journalctl -u ($unit)"
    if (^test -S "@runtime@/bus" | complete | get exit_code) == 0 {
        ^notify-send --urgency=critical "Maintenance failed" $"($unit) failed. Inspect its system journal." | complete | ignore
    }
}
