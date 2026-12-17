# nixos-backup: runs restic-mac-mini as a transient systemd unit, so systemd loads the backup
# credentials and the caller never reads them. Usage: sudo nixos-backup RESTIC_SUBCOMMAND [ARGS...]
# @systemdRun@, @restic@, @username@ and @credentialRoot@ are filled in by Nix.

def --wrapped main [...args: string] {
    if (^id -u | str trim) != "0" {
        print -e "Run with sudo; private backup credentials are loaded by systemd."
        exit 1
    }
    if ($args | is-empty) {
        print -e "usage: sudo nixos-backup RESTIC_SUBCOMMAND [ARGS...]"
        exit 2
    }
    let loads = ["password" "ssh-key" "known-hosts"] | each {|name| $"--property=LoadCredential=($name):@credentialRoot@/($name)" }
    ^"@systemdRun@" --wait --pipe --collect --unit=nixos-backup-maintenance $"--uid=@username@" ...$loads --property=CacheDirectory=restic-backups-mac-mini --property=CacheDirectoryMode=0700 "@restic@" ...$args
}
