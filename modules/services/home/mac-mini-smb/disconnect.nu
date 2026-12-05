# mac-mini-disconnect: stops the SMB mount and locks the credential again.
# @unlock@ (the user-credentials package) is filled in by Nix.

def main [] {
    ^systemctl --user stop mac-mini-smb.service
    ^"@unlock@" lock-smb
}
