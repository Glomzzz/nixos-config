"""Assert event counts for synthetic QEMU input and emit no input diagnostics."""
import selectors
import sys
import time
from pathlib import Path

from evdev import InputDevice, ecodes


def device(kind):
    if kind == "physical":
        return InputDevice("/dev/input/motion-remap-keyboard")
    for path in Path("/dev/input").glob("event*"):
        candidate = InputDevice(path)
        if candidate.name == "Motion Remap Keyboard":
            return candidate
        candidate.close()
    raise RuntimeError("guest output device absent")


kind, state, case = sys.argv[1:]
dev = device(kind)
expected = {
    "plain": (ecodes.KEY_A, None),
    "translated": (ecodes.KEY_HOME, ecodes.KEY_H),
    "translated-tap": (ecodes.KEY_HOME, ecodes.KEY_H),
    "revoked": (ecodes.KEY_HOME, ecodes.KEY_H),
    "passed": (ecodes.KEY_H, ecodes.KEY_HOME),
}[case]
counts = [0, 0, 0]
forbidden = False
pressed_at = released_at = None
with selectors.DefaultSelector() as sel:
    sel.register(dev, selectors.EVENT_READ)
    Path(state + ".ready").touch()
    end = time.monotonic() + 3.0
    while time.monotonic() < end:
        if not sel.select(max(0, end - time.monotonic())):
            break
        for event in dev.read():
            if event.type != ecodes.EV_KEY:
                continue
            if event.code == expected[0] and 0 <= event.value <= 2:
                counts[event.value] += 1
                if event.value == 1:
                    pressed_at = event.timestamp()
                    if case == "revoked":
                        Path("/run/user/1000/motion-test-focus").write_text("unknown")
                elif event.value == 0:
                    released_at = event.timestamp()
            forbidden |= event.code == expected[1]
    checks = {"one_press": counts[1] == 1, "one_release": counts[0] == 1, "no_conflict": not forbidden}
    if kind == "output":
        checks["all_released"] = not dev.active_keys()
    if case in ("translated", "revoked"):
        # No independent kernel repeat stream: niri/Kitty own repeat. Check
        # that the virtual target stays held, except on an explicit revocation.
        held = (released_at or 0) - (pressed_at or 0)
        checks["no_injected_repeat"] = counts[2] == 0
        checks["held_for_expected_duration"] = held > 0.65 if case == "translated" else 0 <= held < 0.50
    success = all(checks.values())
    Path(state + ".result").write_text("ok" if success else "failed: " + ", ".join(k for k, ok in checks.items() if not ok))
    sys.exit(0 if success else 1)
