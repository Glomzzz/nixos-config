"""Kitty 0.51 pane identity only; no keyboard, text, title or argv access."""
import json
import os
import socket
import time

from kitty.fast_data_types import add_timer, current_focused_os_window_id

_generation = 0
_last = object()


def _start(pid):
    try:
        with open(f"/proc/{pid}/stat", "rb") as stat:
            return int(stat.read(4096).rsplit(b")", 1)[1].split()[19])
    except (OSError, ValueError, IndexError):
        return None


def _pane(boss):
    os_window = current_focused_os_window_id()
    manager = boss.os_window_map.get(os_window)
    tab = manager.active_tab if manager else None
    window = tab.active_window if tab else None
    if window is None or not window.is_focused or window.os_window_id != os_window:
        return None
    child = window.child
    if not child.pid or child.child_fd is None:
        return None
    try:
        group = os.tcgetpgrp(child.child_fd)
    except OSError:
        return None
    start = _start(child.pid)
    if group <= 0 or start is None:
        return None
    return {"window_id": window.id, "root_pid": child.pid, "root_start": start,
            "foreground_pgrp": group}


def _send(pane):
    global _generation, _last
    runtime = os.getenv("XDG_RUNTIME_DIR")
    if not runtime:
        return
    pid = os.getpid()
    start = _start(pid)
    if start is None:
        return
    if pane != _last:
        _generation += 1
        _last = pane
    report = {"version": 1, "kitty_pid": pid, "kitty_start": start,
              "generation": _generation, "heartbeat_ns": time.monotonic_ns(), "focused": pane}
    try:
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as sock:
            sock.setblocking(False)
            sock.connect(os.path.join(runtime, "motion-remap", "focus.sock"))
            sock.sendall(json.dumps(report, separators=(",", ":")).encode("ascii") + b"\n")
    except OSError:
        # Dropping one report is safe: the previous one expires.
        pass


def on_load(boss, _data):
    add_timer(lambda _timer: _send(_pane(boss)), 0.025, True)


def on_focus_change(boss, window, data):
    if data.get("focused"):
        _send(_pane(boss))
    elif isinstance(_last, dict) and _last["window_id"] == window.id:
        _send(None)


def on_close(_boss, window, _data):
    if isinstance(_last, dict) and _last["window_id"] == window.id:
        _send(None)
