"""Guest-only niri IPC fixture. A file selects which synthetic window has focus."""
import asyncio
import json
import os
from pathlib import Path


ROOT = Path(os.environ["XDG_RUNTIME_DIR"])
SOCKET = ROOT / "niri-fixture.sock"
CONTROL = ROOT / "motion-test-focus"


def frame(value):
    return json.dumps(value).encode("ascii") + b"\n"


def window():
    fixture = CONTROL.read_text().strip() == "fixture"
    return {"id": int(fixture) + 1, "pid": os.getpid(), "is_focused": True,
            "app_id": "org.example.MotionTest" if fixture else "test.unknown"}


async def handle(reader, writer):
    try:
        request = json.loads(await reader.readline())
        if request == "FocusedWindow":
            writer.write(frame({"Ok": {"FocusedWindow": window()}}))
            await writer.drain()
        elif request == "EventStream":
            writer.write(frame({"Ok": "Handled"}))
            last = window()
            writer.write(frame({"WindowsChanged": {"windows": [last]}}))
            writer.write(frame({"OverviewOpenedOrClosed": {"is_open": False}}))
            await writer.drain()
            while True:
                selected = window()
                if selected != last:
                    writer.write(frame({"WindowsChanged": {"windows": [selected]}}))
                    await writer.drain()
                    last = selected
                await asyncio.sleep(0.01)
    except (ConnectionError, ValueError):
        pass
    finally:
        writer.close()


async def main():
    CONTROL.write_text("fixture")
    SOCKET.unlink(missing_ok=True)
    async with await asyncio.start_unix_server(handle, SOCKET) as server:
        await server.serve_forever()


asyncio.run(main())
