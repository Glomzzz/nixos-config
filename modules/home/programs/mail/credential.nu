#!/usr/bin/env -S nu --no-config-file
# infomaniak-password: explicit, scoped access to the mailbox password in GNOME's Login keyring.
# Lookup and check never unlock the keyring, create a collection, or fall back to GPG.
#
#   infomaniak-password [lookup | check | store | import-pass]     (default: check)
#
# secret-tool (libsecret) runs each store or lookup in one process, so the Secret Service session it opens stays
# valid for the whole call. The password reaches secret-tool on stdin and comes back on stdout, never in argv.
# gdbus is used only to read the collection's Locked property.
#
# @account@, @passProgram@, @passwordStore@, @gdbus@, @pinentry@ and @secretTool@ are filled in by Nix. Error messages
# never include the secret.

const ACCOUNT = "@account@"
const PASS = "@passProgram@"
const PASSWORD_STORE = "@passwordStore@"
const GDBUS = "@gdbus@"
const PINENTRY = "@pinentry@"
const SECRET_TOOL = "@secretTool@"
const COLLECTION = "/org/freedesktop/secrets/collection/login"

# Errors from this script start with "credential: " and are shown as they are. Keyring errors stay generic.
def credential-fail [message: string] {
    error make {msg: $"credential: ($message)"}
}

def keyring-fail [] {
    error make {msg: "keyring: Cannot access the Login keyring."}
}

# The Login keyring must be the encrypted GNOME format (magic "GnomeKeyring\n\r\0\n").
def require-encrypted-keyring [] {
    let data_home = (if (($env | get -o XDG_DATA_HOME | default "") != "") { $env.XDG_DATA_HOME } else { $env.HOME | path join ".local" "share" })
    let path = ($data_home | path join "keyrings" "login.keyring")
    let encrypted = (try { (open --raw $path | into binary | bytes at 0..15) == 0x[476e6f6d654b657972696e670a0d000a] } catch { false })
    if not $encrypted {
        credential-fail "An encrypted Login keyring is required. Set a non-empty Login keyring password in Passwords and Keys (seahorse); do not recreate it."
    }
}

# True when the Login collection is locked.
def collection-locked []: nothing -> bool {
    let result = (^$GDBUS call --session --dest org.freedesktop.secrets --object-path $COLLECTION --method org.freedesktop.DBus.Properties.Get "'org.freedesktop.Secret.Collection'" "'Locked'" | complete)
    if $result.exit_code != 0 { keyring-fail }
    $result.stdout | str contains "<true>"
}

# The attributes that identify this account's item.
def attributes []: nothing -> list<string> {
    ["application" "nixos-mail" "service" "infomaniak" "account" $ACCOUNT]
}

# Number of matching items. Only the "[path]" header lines are counted, so no secret is printed or kept.
def item-count []: nothing -> int {
    let attrs = (attributes)
    let result = (^$SECRET_TOOL search --all ...$attrs | complete)
    $result.stdout | lines | where {|line| $line starts-with "[" } | length
}

def validate-password [raw: string]: nothing -> string {
    let password = ($raw | str replace -r '[\r\n]+$' '')
    if ($password == "") or ($password =~ '[\r\n\x00]') {
        credential-fail "The mailbox password must be one non-empty line."
    }
    $password
}

def read-password []: nothing -> string {
    if (item-count) != 1 {
        credential-fail "Mailbox credential missing or ambiguous; run infomaniak-password store (or import-pass) in a terminal."
    }
    let attrs = (attributes)
    let result = (^$SECRET_TOOL lookup ...$attrs | complete)
    if $result.exit_code != 0 { keyring-fail }
    validate-password $result.stdout
}

# Creates or replaces the item for this account. The password goes in on stdin.
def store-password [password: string] {
    let attrs = (attributes)
    let result = ($password | ^$SECRET_TOOL store --label $"Infomaniak mail: ($ACCOUNT)" ...$attrs | complete)
    if $result.exit_code != 0 { keyring-fail }
}

# Hidden input through pinentry, on the terminal TTY. Fails when the prompt is cancelled.
def ask-password []: nothing -> string {
    let tty = (^tty | complete | get stdout | str trim)
    let commands = ([
        $"OPTION ttyname=($tty)"
        "SETTITLE infomaniak-password"
        "SETDESC Infomaniak mailbox device password for the nixos-mail account."
        "SETPROMPT Infomaniak mailbox device password:"
        "GETPIN"
        "BYE"
    ] | str join "\n") + "\n"
    let result = ($commands | ^$PINENTRY | complete)
    let data = ($result.stdout | lines | where {|line| $line starts-with "D " })
    if ($result.exit_code != 0) or ($data | is-empty) {
        credential-fail "Password entry was cancelled or unavailable; nothing was stored."
    }
    let text = ($data | first | str substring 2..)
    validate-password ($text | str replace -a "%0D" "\r" | str replace -a "%0A" "\n" | str replace -a "%25" "%")
}

# The password from the password store, which the YubiKey unlocks. Its first line is the password.
def import-pass []: nothing -> string {
    let result = (with-env {PASSWORD_STORE_DIR: $PASSWORD_STORE} { ^$PASS show "email/infomaniak" | complete })
    if $result.exit_code != 0 {
        credential-fail "pass could not decrypt the mailbox password. Unlock the YubiKey and retry; nothing was stored."
    }
    validate-password $result.stdout
}

def main [action?: string] {
    let choice = ($action | default "check")
    if $choice not-in ["lookup" "check" "store" "import-pass"] {
        print -e "usage: infomaniak-password [lookup | check | store | import-pass]"
        exit 2
    }
    try {
        if (($ACCOUNT | str contains "'") or ($ACCOUNT | str contains "\\")) {
            credential-fail "The account name cannot contain quotes or backslashes."
        }
        require-encrypted-keyring
        if (collection-locked) {
            credential-fail "Login keyring is locked; unlock it in Passwords and Keys or sign in with your login/keyring password."
        }
        match $choice {
            "lookup" => { print (read-password) }
            "check" => { read-password | ignore }
            "store" => {
                if not (is-terminal --stdin) { credential-fail "Run store interactively in a terminal." }
                store-password (ask-password)
                print -e "Mailbox password stored in the encrypted Login keyring."
            }
            "import-pass" => {
                store-password (import-pass)
                print -e "Mailbox password stored in the encrypted Login keyring."
            }
        }
        exit 0
    } catch {|error|
        if ($error.msg | str starts-with "credential: ") {
            print -e ("Mail credential unavailable: " + ($error.msg | str replace "credential: " ""))
        } else {
            print -e "Cannot access the Login keyring. Check Passwords and Keys (seahorse)."
        }
        exit 1
    }
}
