#!/usr/bin/env -S nu --no-config-file
# sops-save-yubikey-pin: saves the existing OpenPGP USER PIN as SOPS ciphertext for this host. The PIN is typed twice
# into pinentry on this terminal, and is never echoed. The card PIN and the card are not touched.
#
# The PIN reaches pinentry and sops over pipes, never argv or a file. @sops@, @pinentry@, @hostname@ and @repo@ are
# filled in by Nix.

const SOPS = "@sops@"
const PINENTRY = "@pinentry@"
const HOSTNAME = "@hostname@"
const DEFAULT_REPO = "@repo@"

def fail [message: string] {
    error make {msg: $message}
}

# Assuan percent-escapes %, CR and LF in data lines; this undoes that for the PIN pinentry returns.
def assuan-unescape [text: string]: nothing -> string {
    $text | str replace -a "%0D" "\r" | str replace -a "%0A" "\n" | str replace -a "%25" "%"
}

# Reads one line of hidden input through pinentry, on the terminal TTY. Fails when the prompt is cancelled.
def ask-pin [description: string, tty: string]: nothing -> string {
    let commands = ([
        $"OPTION ttyname=($tty)"
        "SETTITLE sops-save-yubikey-pin"
        $"SETDESC ($description)"
        "SETPROMPT OpenPGP user PIN:"
        "GETPIN"
        "BYE"
    ] | str join "\n") + "\n"
    let result = ($commands | ^$PINENTRY | complete)
    let data = ($result.stdout | lines | where {|line| $line starts-with "D " })
    if ($result.exit_code != 0) or ($data | is-empty) {
        fail "PIN entry was cancelled or unavailable."
    }
    assuan-unescape ($data | first | str substring 2..)
}

# A 6-127 byte UTF-8 PIN without control characters.
def valid-pin [pin: string]: nothing -> bool {
    let size = ($pin | into binary | bytes length)
    (($size >= 6) and ($size <= 127)) and (not ($pin =~ '[\x00-\x1f\x7f]'))
}

# SOPS ciphertext of the PIN, produced inside the repository so its .sops.yaml rules apply. The plaintext goes in on stdin.
def encrypt-pin [pin: string, relative: string, repository: string]: nothing -> string {
    let payload = ({openpgp_user_pin: $pin} | to json -r)
    let result = (do {
        cd $repository
        $payload | ^$SOPS --encrypt --filename-override $relative --input-type json --output-type yaml /dev/stdin | complete
    })
    if ($result.exit_code != 0) or (not ($result.stdout | str starts-with "openpgp_user_pin: ENC[AES256_GCM,")) {
        fail "SOPS encryption failed; the PIN was not saved."
    }
    $result.stdout
}

# Writes the ciphertext through a temporary file in the same directory. Without --replace, an existing target is never overwritten.
def save-ciphertext [target: string, ciphertext: string, replace: bool]: nothing -> nothing {
    let dir = ($target | path dirname)
    let tmp = (^mktemp $"($dir)/.yubikey-pin-XXXXXXXX" | str trim)
    let saved = (try {
        $ciphertext | save -f --raw $tmp
        ^sync --data $tmp
        if $replace {
            ^mv -f $tmp $target
        } else {
            # ln fails if the target appeared meanwhile, which keeps the install no-clobber.
            ^ln $tmp $target
        }
        true
    } catch {
        false
    })
    ^rm -f $tmp
    if not $saved { fail "Could not write the encrypted PIN." }
}

def main [--replace, --repo: string] {
    try {
        if not ((is-terminal --stdin) and (is-terminal --stderr)) {
            fail "Run in a local terminal; refusing non-TTY PIN input."
        }
        let repository = (($repo | default $DEFAULT_REPO) | path expand)
        if not (($repository | path join ".sops.yaml") | path exists) or not (($repository | path join "flake.nix") | path exists) {
            fail "Run from the private nixos-secrets repository, or supply --repo."
        }
        let relative = $"secrets/hosts/($HOSTNAME)-yubikey-pin.yaml"
        let target = ($repository | path join $relative)
        let is_link = ((try { $target | path type } catch { "" }) == "symlink")
        if $is_link or ((($target | path exists)) and (not $replace)) {
            fail "Encrypted PIN already exists; use --replace explicitly to update it."
        }
        print "Enter the CURRENT OpenPGP USER PIN, not the admin or FIDO PIN."
        print "This does not change the card PIN. The laptop will be able to decrypt the saved PIN."
        let tty = (^tty | complete | get stdout | str trim)
        let pin = (ask-pin "Enter the OpenPGP USER PIN for this host." $tty)
        if not (valid-pin $pin) {
            fail "Expected a 6-127-byte UTF-8 PIN without control characters."
        }
        let confirmation = (ask-pin "Confirm the OpenPGP USER PIN." $tty)
        if $pin != $confirmation {
            fail "PIN entries did not match; nothing was saved."
        }
        let ciphertext = (encrypt-pin $pin $relative $repository)
        save-ciphertext $target $ciphertext $replace
        print $"Saved ciphertext only to ($target)"
        print "Build/test and activate NixOS to install the restricted runtime secret."
        exit 0
    } catch {
        # No subprocess or secret detail: these messages can come from input that is secret.
        print -e "PIN was not saved. Check the terminal, matching PIN entries, SOPS rules, and --replace if updating."
        exit 1
    }
}
