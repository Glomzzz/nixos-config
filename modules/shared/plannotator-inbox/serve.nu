# Start the Inbox with codex-shim.nu ahead of the installed codex. `exec` keeps the PID, which
# the follow scripts compare with the service manager's.
def main [] {
    $env.PATH = ($env.PATH | prepend "@shimDir@")
    exec @plannotator@ inbox --no-open
}
