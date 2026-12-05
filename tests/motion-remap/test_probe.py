"""Exercise the probe executable using a synthetic niri socket only."""
import json
import os
import selectors
import socket
import subprocess
import sys
import tempfile
import threading
from pathlib import Path


WINDOW = {"id": 7, "app_id": "org.example.MotionTest", "pid": 101, "is_focused": True,
          "title": "synthetic title must not be printed"}
ROOT = Path(__file__).resolve().parents[2]


def frame(value):
    return json.dumps(value).encode("ascii") + b"\n"


def main(binary):
    with tempfile.TemporaryDirectory(prefix="motion-probe-") as runtime:
        runtime = Path(runtime)
        niri_sock = runtime / "niri.sock"
        policy_path = runtime / "policy.toml"
        policy = (ROOT / "dotfiles/motion/remap.toml").read_text()
        policy_path.write_text(policy.replace("enabled = false", "enabled = true", 1))
        focus = [WINDOW]
        replay_sent = threading.Event()
        with socket.socket(socket.AF_UNIX) as server:
            server.bind(str(niri_sock))
            server.listen()
            server.settimeout(0.1)
            stream = []
            stop = threading.Event()

            def serve():
                while not stop.is_set():
                    try:
                        conn, _ = server.accept()
                    except TimeoutError:
                        continue
                    conn.settimeout(1)
                    request = json.loads(conn.makefile("rb").readline(4096))
                    if request == "EventStream":
                        stream.append(conn)
                        conn.sendall(frame({"Ok": "Handled"}) + frame({"WorkspacesChanged": {"workspaces": []}}))
                        replay_sent.set()
                    else:
                        with conn:
                            assert request == "FocusedWindow"
                            conn.sendall(frame({"Ok": {"FocusedWindow": focus[0]}}))

            worker = threading.Thread(target=serve, daemon=True)
            worker.start()
            environment = {**os.environ, "NIRI_SOCKET": str(niri_sock), "XDG_RUNTIME_DIR": str(runtime)}
            with subprocess.Popen([binary, str(runtime), str(policy_path)], env=environment,
                                  stdout=subprocess.PIPE, stderr=subprocess.PIPE) as proc, selectors.DefaultSelector() as sel:
                sel.register(proc.stdout, selectors.EVENT_READ)

                def expect(label):
                    assert sel.select(timeout=2), "no route update"
                    assert proc.stdout.readline() == label + b"\n", "unexpected route update"

                try:
                    assert replay_sent.wait(2), "event stream handshake failed"
                    expect(b"pass")  # The query already reports a window, but no replay has arrived.
                    stream[0].sendall(frame({"WindowsChanged": {"windows": [WINDOW]}}))
                    stream[0].sendall(frame({"OverviewOpenedOrClosed": {"is_open": False}}))
                    expect(b"gtk-motion-fixture")
                    stream[0].sendall(frame({"OverviewOpenedOrClosed": {"is_open": True}}))
                    expect(b"pass")
                    stream[0].sendall(frame({"OverviewOpenedOrClosed": {"is_open": False}}))
                    expect(b"gtk-motion-fixture")
                    focus[0] = {**WINDOW, "pid": 102}
                    expect(b"pass")  # Query/stream disagreement revokes the probe result.
                    focus[0] = WINDOW
                    expect(b"gtk-motion-fixture")
                    stream[0].sendall(frame({"WindowFocusChanged": {"id": None}}))
                    expect(b"pass")  # The query must not resurrect stale focus.
                    stream[0].sendall(frame({"WindowFocusChanged": {"id": 7}}))
                    expect(b"gtk-motion-fixture")
                    stream[0].close()
                    expect(b"pass")
                    assert proc.wait(timeout=2) == 1
                    assert proc.stderr.read() == b"motion-focus-probe: routing unavailable\n"
                finally:
                    if proc.poll() is None:
                        proc.kill()
                    stop.set()
                    worker.join(timeout=2)
                    for conn in stream:
                        conn.close()
        assert not (runtime / "motion-remap/focus.sock").exists()


if __name__ == "__main__":
    main(sys.argv[1])
