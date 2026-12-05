import importlib.util
import json
import os
import socket
import sys
import tempfile
import unittest
from pathlib import Path
from types import ModuleType, SimpleNamespace as NS
from unittest.mock import patch


class Watcher(unittest.TestCase):
    def test_pane_tab_overlay_window_and_heartbeat(self):
        selected = [21]
        timer = []
        kitty = ModuleType("kitty")
        fast = ModuleType("kitty.fast_data_types")
        fast.current_focused_os_window_id = lambda: selected[0]
        fast.add_timer = lambda fn, period, repeat: timer.append(fn)
        path = Path(__file__).resolve().parents[2] / "dotfiles/motion/kitty-focus.py"
        spec = importlib.util.spec_from_file_location("watcher_fixture", path)
        watcher = importlib.util.module_from_spec(spec)
        with patch.dict(sys.modules, {"kitty": kitty, "kitty.fast_data_types": fast}):
            spec.loader.exec_module(watcher)

        def pane(id, window):
            return NS(id=id, os_window_id=window, is_focused=True, child=NS(pid=id + 100, child_fd=id))

        first, split, overlay, other = pane(1, 21), pane(2, 21), pane(3, 21), pane(4, 22)
        tab = NS(active_window=first)
        manager = NS(active_tab=tab)
        boss = NS(os_window_map={21: manager, 22: NS(active_tab=NS(active_window=other))})

        with tempfile.TemporaryDirectory() as runtime, socket.socket(socket.AF_UNIX) as server:
            (Path(runtime) / "motion-remap").mkdir()
            server.bind(str(Path(runtime) / "motion-remap/focus.sock"))
            server.listen()
            server.settimeout(1)

            def recv(window):
                with server.accept()[0] as conn:
                    obj = json.loads(conn.makefile("rb").readline(4096))
                self.assertEqual(set(obj), {"version", "kitty_pid", "kitty_start", "generation", "heartbeat_ns", "focused"})
                self.assertEqual(obj["kitty_pid"], os.getpid())
                if window is None:
                    self.assertIsNone(obj["focused"])
                else:
                    self.assertEqual(obj["focused"], {"window_id": window.id, "root_pid": window.child.pid,
                                                     "root_start": window.child.pid + 1, "foreground_pgrp": window.id + 200})
                return (obj["generation"], obj["heartbeat_ns"])

            with patch.dict(os.environ, XDG_RUNTIME_DIR=runtime), patch.object(watcher, "_start", lambda pid: pid + 1), patch.object(watcher.os, "tcgetpgrp", lambda fd: fd + 200):
                watcher.on_load(boss, {})
                tick = timer[0]
                tick(None)
                generation, timestamp = recv(first)
                tick(None)
                same_generation, later = recv(first)
                self.assertEqual(generation, same_generation)
                self.assertLess(timestamp, later)
                tab.active_window = split
                watcher.on_focus_change(boss, split, {"focused": True})
                self.assertGreater(recv(split)[0], generation)
                manager.active_tab = NS(active_window=overlay)
                tick(None)
                recv(overlay)
                watcher.on_close(boss, overlay, {})
                recv(None)
                selected[0] = 22
                tick(None)
                recv(other)
                other.is_focused = False
                tick(None)
                recv(None)


if __name__ == "__main__":
    unittest.main()
