# restic-mac-mini-ssh: the sftp command restic runs for the Mac mini repository. The key and the
# known hosts come from systemd credentials. @ssh@, @proxy@ and @username@ are filled in by Nix.

def credentials-directory []: nothing -> string {
    let directory = ($env | get -o CREDENTIALS_DIRECTORY | default "")
    if $directory == "" {
        print -e "restic-mac-mini-ssh: CREDENTIALS_DIRECTORY: systemd credentials are required"
        exit 1
    }
    $directory
}

def main [] {
    let directory = (credentials-directory)
    ^"@ssh@" -F /dev/null -o BatchMode=yes -o IdentitiesOnly=yes -o IdentityAgent=none -o StrictHostKeyChecking=yes -o GlobalKnownHostsFile=/dev/null -o $"UserKnownHostsFile=($directory)/known-hosts" -o ConnectTimeout=15 -o ServerAliveInterval=30 -o ServerAliveCountMax=3 -o "ProxyCommand=@proxy@ 22 mac-mini" -i $"($directory)/ssh-key" -s "@username@@mac-mini" sftp
}
