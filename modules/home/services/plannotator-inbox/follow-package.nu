# Restarts the Inbox's systemd service when the running Inbox is a different version from the
# installed plannotator. Run from Home Manager activation after systemd has reloaded the unit
# files, so the restart uses the new ExecStart. Never fails the activation: problems are
# reported and skipped.
def main [] {
    if ($env.XDG_RUNTIME_DIR? | is-empty) {
        $env.XDG_RUNTIME_DIR = $"/run/user/(^id -u | str trim)"
    }
    let unit = "plannotator-inbox.service"
    let active = (^systemctl --user is-active --quiet $unit | complete).exit_code == 0
    if not $active {
        return
    }
    let status = (^plannotator inbox status --json | complete)
    if $status.exit_code != 0 {
        print -e "plannotator-inbox-follow: could not read the Inbox status; leaving it running."
        return
    }
    let inbox = (try { $status.stdout | from json } catch { null })
    if $inbox == null or not ($inbox.running? | default false) {
        return
    }
    if $inbox.version? == $inbox.cli_version? {
        return
    }
    print $"Restarting the Plannotator Inbox: ($inbox.version?) -> ($inbox.cli_version?)"
    let restarted = (^systemctl --user restart $unit | complete)
    if $restarted.exit_code != 0 {
        print -e $"plannotator-inbox-follow: restart failed: ($restarted.stderr | str trim)"
    }
}
