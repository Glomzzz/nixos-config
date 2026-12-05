#!/usr/bin/env python3
"""Isolated GTK 4 pilot for the motion remapper; never logs events or buffer text."""
import os
import sys
from pathlib import Path

import gi

gi.require_version("Gtk", "4.0")
gi.require_version("Gdk", "4.0")
from gi.repository import Gdk, Gtk

APP_ID = "org.example.MotionTest"
SAMPLE = "first word, second word\n\n\n   \n" + "wrapped text " * 24 + "汉字 e\u0301\nlast"


def _paragraph(buffer, cursor, forward):
    start = cursor.get_line()
    count = buffer.get_line_count()
    for line in (range(start + 1, count) if forward else range(start - 1, -1, -1)):
        valid, candidate = buffer.get_iter_at_line(line)
        if valid and candidate.ends_line():
            return candidate
    return buffer.get_end_iter() if forward else buffer.get_start_iter()


def move(buffer, action, selecting):
    cursor = buffer.get_iter_at_mark(buffer.get_insert())
    bound = buffer.get_iter_at_mark(buffer.get_selection_bound())
    target = cursor.copy()
    if action == "char-left":
        target.backward_cursor_position()
    elif action == "char-right":
        target.forward_cursor_position()
    elif action == "word-backward":
        target.backward_word_start()
    elif action == "word-forward":
        target.forward_word_end()
    elif action == "line-start":
        target.set_line_offset(0)
    elif action == "line-end":
        if not target.ends_line():
            target.forward_to_line_end()
    elif action == "buffer-start":
        target = buffer.get_start_iter()
    elif action == "buffer-end":
        target = buffer.get_end_iter()
    elif action in ("paragraph-backward", "paragraph-forward"):
        target = _paragraph(buffer, cursor, action == "paragraph-forward")
    else:
        return False
    if selecting or not bound.equal(cursor):
        buffer.select_range(target, bound)
    else:
        buffer.place_cursor(target)
    return True


def decoded(keyval, state):
    ctrl = Gdk.ModifierType.CONTROL_MASK
    shift = Gdk.ModifierType.SHIFT_MASK
    state = int(state) & ~int(Gdk.ModifierType.LOCK_MASK)
    if state & ~int(ctrl | shift):
        return None
    action = {
        Gdk.KEY_Left: ("char-left", "word-backward"),
        Gdk.KEY_Right: ("char-right", "word-forward"),
        Gdk.KEY_Up: (None, "paragraph-backward"),
        Gdk.KEY_Down: (None, "paragraph-forward"),
        Gdk.KEY_Home: ("line-start", "buffer-start"),
        Gdk.KEY_End: ("line-end", "buffer-end"),
    }.get(keyval, (None, None))[bool(state & ctrl)]
    return (action, bool(state & shift)) if action else None


def handle(view, keyval, state):
    action = decoded(keyval, state)
    if action is None:
        return False
    buffer = view.get_buffer()
    move(buffer, *action)
    view.scroll_mark_onscreen(buffer.get_insert())
    return True


def activate(app):
    window = Gtk.ApplicationWindow(application=app, title="Motion fixture")
    window.set_default_size(360, 240)
    view = Gtk.TextView(wrap_mode=Gtk.WrapMode.WORD_CHAR)
    buffer = view.get_buffer()
    buffer.set_text(SAMPLE)
    # Start well inside the wrapped line so both boundaries are observable.
    buffer.place_cursor(buffer.get_iter_at_offset(SAMPLE.index("wrapped text") + 120))
    keys = Gtk.EventControllerKey()
    keys.set_propagation_phase(Gtk.PropagationPhase.CAPTURE)
    keys.connect("key-pressed", lambda _controller, keyval, _code, state: handle(view, keyval, state))
    view.add_controller(keys)
    scroller = Gtk.ScrolledWindow(child=view)
    status = Gtk.Label(xalign=0)
    status.set_margin_start(8)
    box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4)
    scroller.set_vexpand(True)
    box.append(status)
    box.append(scroller)
    window.set_child(box)

    # Show current cursor and anchor, not key events or buffer content. Only
    # the disposable VM enables a machine-readable snapshot of its fixture.
    snapshot = os.environ.get("MOTION_TEST_CURSOR_SNAPSHOT")

    def refresh(*_args):
        cursor = buffer.get_iter_at_mark(buffer.get_insert())
        anchor = buffer.get_iter_at_mark(buffer.get_selection_bound())
        status.set_text(
            f"Cursor: line {cursor.get_line() + 1}, col {cursor.get_line_offset() + 1}  "
            f"Anchor: line {anchor.get_line() + 1}, col {anchor.get_line_offset() + 1}"
        )
        if snapshot:
            path = Path(snapshot)
            temporary = path.with_suffix(".tmp")
            temporary.write_text(f"{cursor.get_offset()} {anchor.get_offset()}\n")
            temporary.replace(path)

    buffer.connect("mark-set", refresh)
    refresh()
    window.present()
    view.grab_focus()


if __name__ == "__main__":
    app = Gtk.Application(application_id=APP_ID)
    app.connect("activate", activate)
    sys.exit(app.run(sys.argv))
