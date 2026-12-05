# Motion remap: operation and coverage

Motion bindings come from [`dotfiles/motion/keys.json`](../dotfiles/motion/keys.json). [`dotfiles/motion/remap.toml`](../dotfiles/motion/remap.toml) specifies which profiles are eligible. Enabling the services alone leaves profile translation off. The worker is always started manually. Verify the approved keyboard and independent recovery path before starting a supervised pilot.

| Surface | Status |
| --- | --- |
| Dedicated GTK fixture (`org.example.MotionTest`) | GTK buffer tests pass for all ten actions and Shift selection. The device-free probe selects the fixture while focused in live niri 26.04 and returns to pass-through on blur. The operator reported an overall pass for both the boundary-only and full GTK trials on the ROG. The temporary full policy was rolled back; the deployment option still exposes only line and buffer boundaries. |
| Dedicated micro build | Adapter tests are synthetic. Disabled: Ctrl+Shift arrow delivery is ambiguous in supported terminal modes, and prompts/help and Backspace fallback are not certified. |
| Native bindings (Emacs, Nushell, pi, Kitty scrollback viewer) | Exempt from remapping. |
| Stock micro, shells, tmux/SSH, other GUI apps and unclassified or stale focus | Pass through. The helper cannot identify a widget inside a window or an editor inside a remote session. |

## Arming and recovery

The NixOS option requires one exact keyboard `ID_PATH` on `seat0` and one named desktop account with a declared UID. The worker uses a separate account and gets only the selected input node and `/dev/uinput`. When an existing seat ACL is present, the udev rule restores the `uinput` group entry without removing the desktop user’s access. The Home Manager option starts the helper with the graphical session and loads the watcher in new Kitty instances; remote control stays off. Match the worker UID and profile options on both sides.

For an approved trial, have a second keyboard or independent recovery session ready **before** arming. Check that the intended fixture is the only enabled GUI profile, the keyboard selection is exact, and no shortcuts intercept the output. Run `sudo systemctl start motion-remap-check.service` first. It uses the worker’s sandbox to check the session, device permissions and virtual keyboard readiness without reading input events, grabbing, or injecting keys. If it fails, inspect `journalctl -u motion-remap-check.service` for a fixed failure label; do not start the worker. Start `motion-remap.service` manually only after this check passes. It also waits for all keys to be up before it grabs. On failure it releases the device and does not restart automatically. If input misbehaves, stop `motion-remap.service` through the recovery path. For rollback disable both options and restart Kitty without the watcher. Physical input recovery must not require restarting the desktop.

The helper sends a profile ID and an expiring permission, never a key command. The worker holds only the state needed to release keys, never logs key identities or text, and disables core dumps. Session loss, a lost lease or device, and output failure disarm it; systemd terminates a hung worker. Focus and keyboard output are not atomic. Do not extend the allowlist if a translated move crosses into another surface during stress testing.

## Boundary-only pilot

The temporary module at `tests/motion-remap/host-pilot.nix` selects the approved ROG keyboard. It is not imported by the default host. Its worker stops automatically after five minutes. Use the internal keyboard for recovery, not the ROG keyboard. `tests/motion-remap/gtk-fixture.nix` builds the synthetic-text fixture and runs the GTK buffer tests.

In the fixture, click in the middle of the long wrapped line before each test. Use the **left Alt** key: the worker treats right Alt (AltGr on many layouts) as an extra modifier and passes it through. The fixture can show the current cursor and anchor without logging any input. Check Ctrl+Alt+H/L against the logical line start/end, and Ctrl+Alt+K/J against the buffer start/end. Repeat all four with Shift and check that the starting point stays fixed as the selection anchor. Also check a plain motion with a selection, reversal across the anchor, a held boundary chord, and Caps in place of Ctrl. After switching away with a boundary chord held, check that it does not move anything in the newly focused window. Use only disposable text for the trial.

Stop the worker from the recovery VT and verify that the ROG keyboard works again without restarting the desktop. In the supervised retry, the operator confirmed that Left Ctrl+Left Alt+H reached logical column 1 on the ROG keyboard only with the worker running. Systemd confirmed a clean stop. The operator subsequently reported that the remaining boundary and recovery checklist passed, without individual check results. Systemd recorded a second clean stop. These boundary-only runs did not cover character, word or paragraph motion.

## Full GTK pilot (separate approval required)

`tests/motion-remap/host-pilot-full.nix` adds the remaining six actions to the same GTK fixture only. It inherits the exact ROG keyboard selection and the five-minute limit. The normal host and the boundary-only pilot do not import it. Build the temporary toplevel without activating it; do not arm it without separate approval and an available internal-keyboard recovery VT.

In the **Motion fixture** on the ROG, use the following pairs. Try each chord both without Shift and with Shift, starting with no selection each time. The fixture shows the cursor and selection anchor. Without Shift, both should land together. With Shift, the anchor should remain where you clicked.

| Start in the fixture | Backward | Forward | Expected destination |
| --- | --- | --- | --- |
| Inside a word on the long wrapped line | Left Ctrl+H | Left Ctrl+L | One character left or right |
| Inside a word on the long wrapped line | Left Alt+H | Left Alt+L | Start or end of that word |
| Inside the long wrapped line | Left Alt+K | Left Alt+J | Previous empty line, skipping the spaces-only line, or end of the buffer (no empty line below) |

For a selection check, hold Shift throughout: move one character right, then move left twice to cross the original anchor. For a boundary regression, Left Ctrl+Left Alt+H should still reach logical column 1. Stop via the internal-keyboard recovery VT, then confirm ordinary ROG typing and arrows work in disposable text. Report any skipped or failing cases separately. A pass would apply only to the fixture, not to other GUI apps or Kitty.

The operator reported an overall pass for this supervised checklist, without individual chord or recovery results. Systemd independently confirmed the no-grab check passed and the worker started and stopped cleanly. The running configuration returned to the boundary-only build, the boot default was unchanged, and the worker was off. No application or terminal profile was added to the allowlist.

## Isolated verification

`tests/motion-remap/vm.nix` uses a QEMU guest keyboard, real guest evdev/uinput and systemd, and synthetic niri IPC windows. It does not open a host keyboard or test a real desktop or terminal. The guest passed manual arming, held-target and no-injected-repeat checks, focus revocation, and recovery after stop, SIGKILL, watchdog timeout, and VT switch. The separate `tests/motion-remap/vm-niri.nix` test passed a real niri/GTK path using QEMU’s emulated keyboard. It checks unarmed input, logical line and buffer endpoints, and both directions of character, word and paragraph motion with and without Shift. It also checks that one character step crosses a base letter and its combining mark together, selections keep their anchor through reversals and plain moves, paragraph motion skips whitespace-only lines, and Caps works as Ctrl. The guest uses the same immutable fixture policy as the separate full GTK pilot; the boundary-only and default configurations are unchanged. It checks cursor and anchor positions in the guest’s synthetic text, not host input. Build the test’s `.driver` output and run `DISPLAY=:0 <driver>/bin/nixos-test-driver` locally with access to the render node (override the `renderNode` argument if needed). QEMU uses `egl-headless`; it does not open a host display window. This does not verify the real ROG keyboard or Kitty delivery. See [`docs/motion-keys.md`](motion-keys.md) for the motion and selection contract.
