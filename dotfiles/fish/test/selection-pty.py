#!/usr/bin/env python3
# Pseudo-terminal check of fish's selection keys (keys.json). Run by test/selection.test.ts.
# Each case starts a fresh fish with the bindings of config.fish, sends kitty's CSI u encodings
# (kitty answers fish's keyboard query, so fish enables the flags kitty uses), and reads the
# selection back through a dump bind.
import os, pty, select, struct, fcntl, termios, time, shlex, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
FISH_DIR = os.path.dirname(HERE)

CTRL_A = b"\x1b[97;5u"
CTRL_B = b"\x1b[98;5u"
CTRL_C = b"\x1b[99;5u"
CTRL_G = b"\x1b[103;5u"
CTRL_H = b"\x1b[104;5u"
CTRL_L = b"\x1b[108;5u"
CTRL_SHIFT_L = b"\x1b[108:76;6u"
CTRL_V = b"\x1b[118;5u"
CTRL_X = b"\x1b[120;5u"
ENTER = b"\r"
F5 = b"\x1b[15~"

INIT = """
set -g fish_function_path {funcs} $fish_function_path
fish_default_key_bindings
source {keys}
source {sel}
bind ctrl-c __motion_copy
bind ctrl-d delete-char
bind ctrl-x __motion_cut
bind ctrl-v __motion_paste
# A selection that Shift did not start, as with fish's own begin-selection bind.
bind ctrl-b begin-selection
function fish_clipboard_copy
    printf 'copy:%s\\n' (commandline -s | string collect) >> $SELECTION_TEST_LOG
end
function fish_clipboard_paste
    commandline -i XY
end
function __selection_test_dump
    set -l s (commandline -s | string collect)
    set -l b (commandline -b | string collect)
    set -l a (set -q __motion_selecting; and echo 1; or echo 0)
    printf 'SEL=%s BUF=%s ACTIVE=%s\\n' "$s" "$b" "$a" > $SELECTION_TEST_OUT
end
bind f5 __selection_test_dump
"""

def answer(fd, chunk):
    # Answer fish's terminal queries as kitty does: keyboard flags, cursor position, device attributes.
    if b"\x1b[?u" in chunk: os.write(fd, b"\x1b[?0u")
    if b"\x1b[6n" in chunk: os.write(fd, b"\x1b[1;1R")
    if b"\x1b[0c" in chunk or b"\x1b[c" in chunk: os.write(fd, b"\x1b[?62;22c")
    if b"\x1b]11;?" in chunk: os.write(fd, b"\x1b]11;rgb:0000/0000/0000\x1b\\")

# Everything fish printed, so a step can be checked for error output.
OUT = []

def pump(fd, seconds):
    end = time.time() + seconds
    while time.time() < end:
        r, _, _ = select.select([fd], [], [], 0.05)
        if r:
            try:
                chunk = os.read(fd, 65536)
            except OSError:
                return
            OUT.append(chunk)
            answer(fd, chunk)

ERROR_MARKS = ("commandline:", "in function '")

def error_output(mark):
    text = b"".join(OUT[mark:]).decode("utf-8", "replace")
    for m in ERROR_MARKS:
        if m in text:
            return text.strip()[:300]
    return None

def run_case(name, steps, want_log, init_path):
    tmp = tempfile.mkdtemp(prefix="fish-selection-")
    out_path = os.path.join(tmp, "state")
    log_path = os.path.join(tmp, "copies")
    env = dict(os.environ, TERM="xterm-kitty", SELECTION_TEST_OUT=out_path, SELECTION_TEST_LOG=log_path)
    pid, fd = pty.fork()
    if pid == 0:
        os.execvpe("fish", ["fish", "-i", "--no-config", "-C", "source " + shlex.quote(init_path)], env)
    fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack("HHHH", 40, 120, 0, 0))
    failures = []
    del OUT[:]
    pump(fd, 2.0)
    for data, expect in steps:
        mark = len(OUT)
        os.write(fd, data)
        pump(fd, 0.6 if data == ENTER else 0.25)
        if expect is not None:
            if os.path.exists(out_path): os.remove(out_path)
            os.write(fd, F5)
            pump(fd, 0.4)
            got = open(out_path).read().strip() if os.path.exists(out_path) else "NO DUMP"
            if got != expect:
                failures.append(f"state: expected [{expect}], got [{got}]")
        err = error_output(mark)
        if err is not None:
            failures.append(f"fish printed an error after {data!r}: {err}")
    got_log = open(log_path).read().splitlines() if os.path.exists(log_path) else []
    if got_log != want_log:
        failures.append(f"copies: expected {want_log}, got {got_log}")
    try:
        os.kill(pid, 9)
        os.waitpid(pid, 0)
    except OSError:
        pass
    return failures

def typed(text):
    return (text.encode(), None)

PREFIX_SEL = [typed("abcdef"), (CTRL_A, None), (CTRL_L, None), (CTRL_L, None), (CTRL_L, None), (CTRL_SHIFT_L, None)]

CASES = [
    ("Shift extends an active selection",
     PREFIX_SEL + [(CTRL_SHIFT_L, "SEL=de BUF=abcdef ACTIVE=1")], []),
    ("a plain motion keeps the selection; C-g at the anchor keeps the text",
     PREFIX_SEL + [(CTRL_H, "SEL= BUF=abcdef ACTIVE=1"), (CTRL_G, "SEL= BUF=abcdef ACTIVE=0")], []),
    ("C-x at the anchor does nothing",
     PREFIX_SEL + [(CTRL_H, None), (CTRL_X, "SEL= BUF=abcdef ACTIVE=0")], []),
    ("cut takes the selection",
     [typed("abcdef"), (CTRL_A, None), (CTRL_SHIFT_L, None), (CTRL_X, "SEL= BUF=bcdef ACTIVE=0")], ["copy:a"]),
    ("copy keeps the text and ends the selection",
     [typed("abcdef"), (CTRL_A, None), (CTRL_SHIFT_L, None), (CTRL_SHIFT_L, None), (CTRL_C, "SEL= BUF=abcdef ACTIVE=0")], ["copy:ab"]),
    ("C-c with no selection does nothing",
     [typed("abc"), (CTRL_C, "SEL= BUF=abc ACTIVE=0")], []),
    ("C-g with no selection clears the line",
     [typed("abc"), (CTRL_G, "SEL= BUF= ACTIVE=0")], []),
    ("paste replaces the selection",
     [typed("abcdef"), (CTRL_A, None), (CTRL_SHIFT_L, None), (CTRL_V, "SEL= BUF=XYbcdef ACTIVE=0")], []),
    ("a selection that Shift did not start still ends first",
     [typed("abc"), (CTRL_A, None), (CTRL_B, None), (CTRL_L, None), (CTRL_G, "SEL= BUF=abc ACTIVE=0")], []),
    ("a new prompt starts with no selection",
     [typed("xyz"), (CTRL_A, None), (CTRL_SHIFT_L, None), (ENTER, None), typed("hello"), (CTRL_G, "SEL= BUF= ACTIVE=0")], []),
]

def main():
    init_dir = tempfile.mkdtemp(prefix="fish-selection-init-")
    init_path = os.path.join(init_dir, "init.fish")
    with open(init_path, "w") as f:
        f.write(INIT.format(
            funcs=shlex.quote(os.path.join(FISH_DIR, "functions")),
            keys=shlex.quote(os.path.join(FISH_DIR, "motion-keys.fish")),
            sel=shlex.quote(os.path.join(FISH_DIR, "motion-selection.fish")),
        ))
    failed = 0
    for name, steps, want_log in CASES:
        problems = run_case(name, steps, want_log, init_path)
        if problems:
            failed += 1
            print("FAIL " + name)
            for p in problems: print("   " + p)
        else:
            print("ok   " + name)
    print(f"{len(CASES) - failed}/{len(CASES)} passed")
    return 1 if failed else 0

if __name__ == "__main__":
    sys.exit(main())
