# Keeps the Maildir base and the account Maildir owner-only: both hold unencrypted message contents. The paths are
# filled in by Nix; the base is relative to the activation directory, as in the Home Manager configuration.
def main [] {
    for dir in ["@maildirBase@" "@maildirAbs@"] {
        ^chmod 700 $dir
    }
}
