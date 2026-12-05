# restic-mac-mini: restic for the Mac mini repository, with the password from systemd credentials.
# @restic@, @repository@ and @sftpOption@ are filled in by Nix.

def --wrapped main [...args: string] {
    let directory = ($env | get -o CREDENTIALS_DIRECTORY | default "")
    if $directory == "" {
        print -e "restic-mac-mini: CREDENTIALS_DIRECTORY: systemd credentials are required"
        exit 1
    }
    with-env {RESTIC_PASSWORD_FILE: ($directory | path join "password"), RESTIC_REPOSITORY: "@repository@"} {
        ^"@restic@" --option "@sftpOption@" ...$args
    }
}
