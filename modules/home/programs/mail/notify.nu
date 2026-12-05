#!/usr/bin/env -S nu --no-config-file
# mail-notify: announces newly delivered messages in the watched mu4e folders.
#
# mbsync delivers unread messages into each folder's new/ and moves them to cur/ once read. After each successful
# sync this lists every watched new/ directory, announces names it has not announced before, and records the listing
# per folder. It reads message headers only and never touches mu's database.
#
# Clicking a notification opens its message in mu4e, or the folder's new mail for a summary. Each notification runs
# in a transient systemd user unit that waits for the click, so this run does not wait for notifications to be
# dismissed.
#
#   mail-notify --folder NAME NEW_DIR STATE [--folder ...] --notify-send PATH --systemd-run PATH --emc PATH

# More arrivals than this in one sync become a single summary notification.
const MAX_SEPARATE = 5
const MAX_BODY = 200

# The header fields of a message, unfolded: lowercased names and values, in order.
def headers-of [text: string]: nothing -> list {
    let block = ($text | str replace -a "\r\n" "\n" | split row "\n\n" | first)
    mut fields = []
    for line in ($block | lines) {
        if ($line =~ '^[ \t]') and (not ($fields | is-empty)) {
            let last = ($fields | last)
            $fields = ($fields | drop 1 | append {name: $last.name, value: ($last.value + $line)})
        } else if ($line | str contains ":") {
            let parts = ($line | split row ":")
            let name = ($parts | first | str lowercase | str trim)
            let value = ($parts | skip 1 | str join ":" | str trim --left)
            $fields = ($fields | append {name: $name, value: $value})
        }
    }
    $fields
}

# The first value of a header, or "" when the message has none.
def header-of [fields: list, name: string]: nothing -> string {
    let found = ($fields | where name == $name)
    if ($found | is-empty) { "" } else { $found | first | get value }
}

# Quoted-printable words: "_" is a space and "=XX" is a byte.
def q-bytes [data: string]: nothing -> binary {
    let parts = ($data | str replace -a "_" " " | split row "=")
    mut hex = ($parts | first | encode hex)
    for part in ($parts | skip 1) {
        $hex = $hex + ($part | str substring 0..1) + ($part | str substring 2.. | encode hex)
    }
    $hex | decode hex
}

def decode-word [charset: string, encoding: string, data: string]: nothing -> string {
    let raw = (if ($encoding | str lowercase) == "b" { $data | decode base64 } else { q-bytes $data })
    $raw | decode ($charset | str lowercase)
}

# RFC 2047 encoded words. Each word is matched whole, so a "?=" inside a Q word cannot end it early. Whitespace
# between two adjacent encoded words is dropped.
def decode-words [text: string]: nothing -> string {
    let rows = ($text | parse -r '(=\?[^?]+\?[BbQq]\?[^?]*\?=)|([^=]+|=)')
    let count = ($rows | length)
    mut out = ""
    for i in 0..<$count {
        let word = (($rows | get $i).capture0 | default "")
        if $word != "" {
            let parts = ($word | parse -r '^=\?([^?]+)\?([BbQq])\?([^?]*)\?=$' | first)
            $out = $out + (decode-word $parts.capture0 $parts.capture1 $parts.capture2)
        } else {
            let plain = (($rows | get $i).capture1 | default "")
            let before = (if $i > 0 { (($rows | get ($i - 1)).capture0 | default "") != "" } else { false })
            let after = (if ($i + 1) < $count { (($rows | get ($i + 1)).capture0 | default "") != "" } else { false })
            if not (($plain | str trim) == "" and $before and $after) {
                $out = $out + $plain
            }
        }
    }
    $out
}

# The sender's display name, or the address when there is none. Only the first address counts.
def sender-of [from: string]: nothing -> string {
    let trimmed = ($from | str trim)
    let sender = if ($trimmed | str contains "<") {
        let name = ($trimmed | split row "<" | first | str trim | str trim --char '"')
        let address = ($trimmed | split row "<" | skip 1 | str join "<" | split row ">" | first | str trim)
        let display = (decode-words $name | str replace -a -r '\s+' ' ' | str trim)
        if $display != "" { $display } else { $address }
    } else {
        $trimmed | split row "," | first | str trim
    }
    $sender | str replace -a -r '\s+' ' ' | str trim
}

# The sender's name (or address), the subject and the Message-ID, as the Python version reported them.
def headline [path: string]: nothing -> record {
    let text = (open --raw $path | into binary | decode utf-8)
    let fields = (headers-of $text)
    let subject = (decode-words (header-of $fields "subject") | str replace -a -r '\s+' ' ' | str trim)
    let msgid = (header-of $fields "message-id" | str trim | str replace -r '^<' '' | str replace -r '>$' '' | str trim)
    {
        sender: (sender-of (header-of $fields "from")),
        subject: (if $subject == "" { "(no subject)" } else { $subject }),
        msgid: $msgid,
    }
}

# An Emacs Lisp string literal for TEXT.
def elisp-string [text: string]: nothing -> string {
    '"' + ($text | str replace -a '\' '\\' | str replace -a '"' '\"') + '"'
}

# The listing recorded by the previous run, or null before the first run.
def read-seen [state: string]: nothing -> any {
    if not ($state | path exists) { return null }
    try {
        open --raw $state | from json
    } catch {
        print -e $"ignoring unreadable state file ($state)"
        null
    }
}

def write-seen [state: string, names: list]: nothing -> nothing {
    mkdir ($state | path dirname)
    let tmp = $"($state).tmp"
    $names | sort | to json -r | save -f --raw $tmp
    mv -f $tmp $state
}

# Starts a transient unit that shows one notification and waits for its click.
def post [opts: record, summary: string, body: string, open_form: string]: nothing -> int {
    let result = (^$opts.systemd_run --user --collect --quiet -- $nu.current-exe --no-config-file $env.CURRENT_FILE --show $opts.notify_send $opts.emc $summary $body $open_form | complete)
    if $result.exit_code != 0 {
        print -e $"mail-notify: could not start notification: ($result.stderr | str trim)"
        return 1
    }
    0
}

# Shows one notification; if it is clicked, opens its target in Emacs. Runs in the transient unit started by post.
# The values are positional: nushell quotes "--flag=value" arguments that contain spaces when it runs a script.
def show [args: list<string>]: nothing -> int {
    let notify_send = ($args | get -o 0 | default "")
    let emc = ($args | get -o 1 | default "")
    let raw_summary = ($args | get -o 2 | default "")
    let raw_body = ($args | get -o 3 | default "")
    let open_form = ($args | get -o 4 | default "")
    # Notification daemons render Pango markup, so message text is escaped (html.escape with quote=False).
    let summary = ($raw_summary | str replace -a "&" "&amp;" | str replace -a "<" "&lt;" | str replace -a ">" "&gt;")
    let text = ($raw_body | str substring 0..($MAX_BODY - 1))
    let body = ($text | str replace -a "&" "&amp;" | str replace -a "<" "&lt;" | str replace -a ">" "&gt;")
    let result = (^$notify_send --app-name=Mail --icon=mail-unread --action=default=Open $summary $body | complete)
    if $result.exit_code != 0 {
        print -e $"notify-send exited with status ($result.exit_code)"
    } else if ($result.stdout | str trim) == "default" {
        # Same frame policy as the email launcher; emc starts the daemon if needed.
        ^$emc --create-frame --no-wait --eval $open_form | complete | ignore
    }
    0
}

# Announces the new mail in one folder; returns 1 when a notification could not be started.
def watch [opts: record, name: string, dir: string, state: string]: nothing -> int {
    let current = (ls $dir | where type == file | each {|file| {name: ($file.name | path basename), path: $file.name, modified: $file.modified} })
    let seen = (read-seen $state)
    if $seen == null {
        # The first run only records mail that is already waiting.
        write-seen $state ($current | get name)
        return 0
    }
    let fresh = ($current | where {|file| not ($file.name in $seen) } | sort-by modified)
    let quoted = (elisp-string $name)
    let folder_form = $"\(mail/open-notified-folder ($quoted)\)"
    mut failed = 0
    if ($fresh | length) > $MAX_SEPARATE {
        $failed = $failed + (post $opts $"($fresh | length) new emails" "Open mu4e to read them." $folder_form)
    } else {
        for file in $fresh {
            let info = (try { headline $file.path } catch { null })
            if $info == null { continue }
            let summary = (if $info.sender != "" { $"New mail from ($info.sender)" } else { "New mail" })
            let form = (if $info.msgid != "" {
                let id = (elisp-string $info.msgid)
                $"\(mail/open-notified-message ($id)\)"
            } else {
                $folder_form
            })
            $failed = $failed + (post $opts $summary $info.subject $form)
        }
    }
    write-seen $state ($current | get name)
    if $failed > 0 { 1 } else { 0 }
}

def --wrapped main [...args: string] {
    if ($args | get -o 0) == "--show" {
        exit (show ($args | skip 1))
    }
    mut folders = []
    mut notify_send = ""
    mut systemd_run = ""
    mut emc = ""
    mut i = 0
    while $i < ($args | length) {
        let flag = ($args | get $i)
        match $flag {
            "--folder" => {
                $folders = ($folders | append {name: ($args | get ($i + 1)), dir: ($args | get ($i + 2)), state: ($args | get ($i + 3))})
                $i = $i + 4
            }
            "--notify-send" => { $notify_send = ($args | get ($i + 1)); $i = $i + 2 }
            "--systemd-run" => { $systemd_run = ($args | get ($i + 1)); $i = $i + 2 }
            "--emc" => { $emc = ($args | get ($i + 1)); $i = $i + 2 }
            _ => {
                print -e $"unknown argument: ($flag)"
                exit 2
            }
        }
    }
    if ($folders | is-empty) or ($notify_send == "") or ($systemd_run == "") or ($emc == "") {
        print -e "usage: mail-notify --folder NAME NEW_DIR STATE ... --notify-send PATH --systemd-run PATH --emc PATH"
        exit 2
    }
    let opts = {notify_send: $notify_send, systemd_run: $systemd_run, emc: $emc}
    # A failing folder (for example, a missing directory) must not stop the others.
    mut status = 0
    for folder in $folders {
        let result = (try { watch $opts $folder.name $folder.dir $folder.state } catch {|error|
            print -e $"mail-notify: ($folder.name): ($error.msg)"
            1
        })
        if $result != 0 { $status = 1 }
    }
    exit $status
}
