# user-credentials: explicit, scoped access to OpenPGP-encrypted user credentials.
#   user-credentials github -- COMMAND [ARGS...]   run COMMAND with the GitHub token in its environment
#   user-credentials unlock-smb                    write the Mac mini SMB credential to the runtime directory
#   user-credentials lock-smb                      remove that credential
# @sops@ and @secretsFile@ are filled in by Nix. Errors never include credential values.

const SOPS = "@sops@"
const SECRETS = "@secretsFile@"

def fail [message: string] {
    error make {msg: $"credential: ($message)"}
}

# Decrypts one section of the secrets file. sops output and errors are captured, never printed.
def decrypt-section [section: string]: nothing -> record {
    let result = (do {
        hide-env --ignore-errors GITHUB_PAT_TOKEN GITHUB_TOKEN GH_TOKEN
        ^$SOPS --decrypt --extract ('["' + $section + '"]') --output-type json $SECRETS | complete
    })
    if $result.exit_code != 0 {
        fail "Decryption failed; check the YubiKey, PIN/touch prompt, and public keyring."
    }
    let data = (try { $result.stdout | from json } catch { fail "Invalid decrypted credential format." })
    if not ($data | describe | str starts-with "record") {
        fail "Expected a credential object."
    }
    $data
}

def required-string [data: record, name: string]: nothing -> string {
    let value = ($data | get -o $name)
    let ok = (($value | describe) == "string") and (($value | str length) > 0) and (not ($value | str contains (char newline))) and (not ($value | str contains (char cr))) and (not ($value | str contains (char nul)))
    if not $ok {
        fail $"Missing or invalid credential field: ($name)."
    }
    $value
}

# A directory that is private, owned by this user, and not a symlink (lstat semantics).
def check-private-directory [path: string, create: bool] {
    if $create and not ($path | path exists) {
        ^mkdir -m 700 $path
    }
    let st = (^stat -c "%F|%u|%a" $path | complete)
    let owner = (^id -u | str trim)
    let fields = ($st.stdout | str trim | split row "|")
    let ok = (($st.exit_code == 0) and (($fields | get -o 0 | default "") == "directory") and (($fields | get -o 1 | default "") == $owner) and ((($fields | get -o 2 | default "x") | into int) mod 100) == 0)
    if not $ok {
        fail "Credential runtime directory must be a private, owned, non-symlink directory."
    }
}

def runtime-root []: nothing -> string {
    let runtime = ($env | get -o XDG_RUNTIME_DIR | default "")
    if ($runtime == "") or (not ($runtime | str starts-with "/")) {
        fail "A private XDG_RUNTIME_DIR is required; refusing a persistent fallback."
    }
    check-private-directory $runtime false
    let root = ($runtime | path join "nixos-credentials")
    check-private-directory $root true
    $root
}

def run-github [args: list<string>] {
    let command = (if ($args | get -o 0 | default "") == "--" { $args | skip 1 } else { $args })
    if ($command | is-empty) {
        fail "Supply a command after '--'; credentials are never printed."
    }
    let data = (decrypt-section "github")
    let token = (required-string $data "pat")
    # The token is set only for the command, which replaces this process: no parent is left to hold it,
    # and signals reach the command directly.
    load-env {GH_TOKEN: $token, GITHUB_TOKEN: $token, GITHUB_PAT_TOKEN: $token}
    exec ($command | first) ...($command | skip 1)
}

def unlock-smb [] {
    let root = (runtime-root)
    let destination = ($root | path join "mac-mini-smb.json")
    let section = (decrypt-section "smb")
    let data = ($section | get -o "mac-mini")
    if not ($data | describe | str starts-with "record") {
        fail "Missing Mac mini SMB credential object."
    }
    let payload = {username: (required-string $data "username"), obscured_password: (required-string $data "obscured_password")}
    # Written beside the destination and renamed into place, so readers never see a partial file.
    let temporary = (^mktemp $"--tmpdir=($root)" .smb.XXXXXX | str trim)
    try {
        $payload | to json | save -f --raw $temporary
        ^mv -f $temporary $destination
    } catch {|err|
        ^rm -f $temporary
        error make {msg: $err.msg}
    }
}

def lock-smb [] {
    let root = (runtime-root)
    ^rm -f ($root | path join "mac-mini-smb.json")
}

def --wrapped main [...args: string] {
    let action = ($args | get -o 0 | default "")
    let rest = ($args | skip 1)
    try {
        match $action {
            "github" => { run-github $rest }
            "unlock-smb" => { unlock-smb }
            "lock-smb" => { lock-smb }
            "" => {
                print -e "usage: user-credentials {github,unlock-smb,lock-smb} ..."
                exit 2
            }
            _ => { fail $"Unsupported credential action: ($action)" }
        }
    } catch {|err|
        # Command launch failures and other system errors stay generic, as before.
        if ($err.msg | str starts-with "credential: ") {
            print -e ("user-credentials: " + ($err.msg | str replace "credential: " ""))
        } else {
            print -e "user-credentials: Credential operation or command launch failed."
        }
        exit 1
    }
}
