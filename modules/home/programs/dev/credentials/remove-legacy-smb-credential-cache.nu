# Removes the old recoverable SMB password cache. The VFS cache is never touched: it can hold writes that have not
# reached the server yet. The path is filled in by Nix.
def main [] {
    rm --force "@smbCredentials@"
}
