{ pkgs, renderNode ? "/dev/dri/renderD128" }:
let
  testPkgs = pkgs.extend (import ../../pkgs);
in
testPkgs.testers.runNixOSTest {
  name = "motion-remap-niri-gtk";
  # Build the driver and run it locally: the sandbox does not expose DRM.
  qemu.package = testPkgs.qemu;
  nodes.machine = { lib, pkgs, ... }: let
    fixture = pkgs.callPackage ./gtk-fixture.nix {};
    # Exercise the same immutable policy as the full GTK pilot. No host
    # keyboard is attached to the guest.
    policy = import ../../pkgs/motion-remap/policy.nix { inherit pkgs; gtkFullTrial = true; };
    startFixture = pkgs.writeShellScript "start-motion-test-fixture" ''
      export GSK_RENDERER=cairo
      export MOTION_TEST_CURSOR_SNAPSHOT="$XDG_RUNTIME_DIR/motion-fixture-offsets"
      printf '%s\n' "$NIRI_SOCKET" > "$XDG_RUNTIME_DIR/motion-niri-socket"
      ${pkgs.motion-remap}/bin/motion-focus-probe "$XDG_RUNTIME_DIR" ${policy}/remap.toml 455 &
      exec ${fixture}/bin/motion-gtk-fixture
    '';
    niriConfig = pkgs.writeText "motion-test-niri.kdl" ''
      input {
        keyboard {
          xkb {
            layout "us"
            options "ctrl:nocaps"
          }
          repeat-delay 600
          repeat-rate 25
        }
      }
      window-rule {
        match app-id="^org[.]example[.]MotionTest$"
        open-focused true
      }
      spawn-at-startup "${startFixture}"
    '';
    session = pkgs.writeShellScript "motion-test-niri-session" ''
      exec ${pkgs.niri}/bin/niri --config ${niriConfig} > "$XDG_RUNTIME_DIR/motion-niri.log" 2>&1
    '';
  in {
    imports = [../../modules/nixos/desktop/motion-remap.nix];
    hardware.graphics.enable = true;
    virtualisation = {
      memorySize = 2048;
      qemu.virtioKeyboard = false;
      qemu.options = ["-vga none -device virtio-vga-gl -display egl-headless,rendernode=${renderNode}"];
    };
    boot.kernelModules = ["atkbd" "virtio_gpu"];
    fonts.packages = [pkgs.dejavu_fonts];
    environment.systemPackages = [pkgs.jq pkgs.niri (pkgs.python3.withPackages (p: [p.evdev]))];
    environment.etc."motion-test-events.py".source = ./vm-events.py;
    users.users.pilot = { isNormalUser = true; uid = 1000; };
    services.greetd = {
      enable = true;
      settings = {
        default_session = { command = "${pkgs.coreutils}/bin/sleep infinity"; user = "pilot"; };
        initial_session = { command = toString session; user = "pilot"; };
      };
    };
    security.pam.services.login.rules.session.systemd.settings.type = "wayland";
    services.motion-remap = {
      enable = true;
      sessionUser = "pilot";
      keyboardPath = "platform-i8042-serio-0";
    };
    systemd.services.motion-remap.serviceConfig.ExecStart = lib.mkForce (
      "${pkgs.motion-remap}/bin/motion-input-worker ${policy}/remap.toml ${policy}/keys.json 1000 seat0"
    );
  };

  testScript = ''
    from datetime import timedelta
    from time import sleep
    from typing import Any

    machine.start()
    machine.wait_for_unit("greetd.service")
    path = "/run/user/1000/motion-fixture-offsets"
    machine.wait_until_succeeds(f"test -s {path}", timeout=timedelta(seconds=45))
    machine.wait_until_succeeds("test -S /run/motion-remap-session/lease.sock", timeout=timedelta(seconds=5))

    def offsets(cursor, anchor):
        machine.wait_until_succeeds(f"grep -qx '{cursor} {anchor}' {path}", timeout=timedelta(seconds=3))

    def chord(*keys):
        assert machine.qmp_client is not None
        for down, sequence in ((True, keys), (False, tuple(reversed(keys)))):
            arguments: Any = {"events": [
                {"type": "key", "data": {"down": down, "key": {"type": "qcode", "data": key}}}
                for key in sequence
            ]}
            machine.qmp_client.send("input-send-event", arguments)
            sleep(0.12)

    offsets(150, 150)
    with subtest("baseline guest key reaches the focused GTK buffer"):
        niri = 'NIRI_SOCKET="$(cat /run/user/1000/motion-niri-socket)" niri msg --json'
        selector = "'.[] | select(.app_id == \"org.example.MotionTest\") | .id'"
        try:
            machine.wait_until_succeeds(f"{niri} windows | jq -er {selector}", timeout=timedelta(seconds=6))
            window = int(machine.succeed(f"{niri} windows | jq -er {selector}"))
            machine.succeed(f"{niri} action focus-window --id {window}")
            machine.wait_until_succeeds(f"{niri} focused-window | jq -e '.id == {window}'", timeout=timedelta(seconds=4))
            chord("right")
            offsets(151, 151)
            chord("left")
            offsets(150, 150)
        except Exception:
            print(machine.execute(f"{niri} outputs; {niri} windows; {niri} focused-window")[1])
            print(machine.succeed(f"cat {path}; tail -60 /run/user/1000/motion-niri.log"))
            raise
    with subtest("the same source chord does not navigate with the worker off"):
        chord("ctrl", "alt", "h")
        offsets(150, 150)
    with subtest("guest keyboard to niri to GTK delivers motion"):
        machine.succeed("systemctl start motion-remap.service")
        try:
            # Establish that niri opened the uinput event node before testing delivery.
            machine.wait_until_succeeds(
                'v=$(for p in /sys/class/input/event*; do [ "$(cat "$p/device/name")" = "Motion Remap Keyboard" ] && basename "$p"; done); '
                'test -n "$v" && ls -l /proc/$(pgrep -x niri)/fd | grep -q "/dev/input/$v$"',
                timeout=timedelta(seconds=5),
            )
            capture = "/run/motion-test-niri-events"
            machine.succeed(f"systemd-run --collect --quiet python3 /etc/motion-test-events.py output {capture} translated-tap")
            machine.wait_until_succeeds(f"test -e {capture}.ready", timeout=timedelta(seconds=3))
            chord("ctrl", "alt", "h")
            machine.wait_until_succeeds(f"test -s {capture}.result", timeout=timedelta(seconds=5))
            result = machine.succeed(f"cat {capture}.result").strip()
            assert result == "ok", result
            offsets(30, 30)

            def steps(*cases):
                for source, cursor, anchor in cases:
                    chord(*source.split())
                    offsets(cursor, anchor)

            with subtest("both character directions, Shift anchors, and a combining character"):
                steps(
                    ("ctrl h", 29, 29), ("ctrl l", 30, 30),
                    ("ctrl shift l", 31, 30), ("ctrl shift h", 30, 30),
                    ("ctrl shift h", 29, 30), ("ctrl shift l", 30, 30),
                    ("ctrl alt l", 347, 347),
                    # e + combining acute is one cursor step, not two.
                    ("ctrl h", 345, 345), ("ctrl l", 347, 347),
                    ("ctrl alt h", 30, 30),
                )
            with subtest("both word directions, Shift anchors, and plain motion across an anchor"):
                steps(
                    ("alt l", 37, 37), ("alt h", 30, 30),
                    ("alt shift l", 37, 30), ("alt shift h", 30, 30),
                    ("alt shift h", 19, 30), ("alt l", 23, 30),
                    ("alt l", 37, 30), ("alt shift h", 30, 30),
                )
            with subtest("both paragraph directions, Shift anchors, and blank-line rules"):
                steps(
                    # Stop at each empty line, skip the whitespace-only line,
                    # and fall back to the buffer end when no blank line remains.
                    ("alt k", 25, 25), ("alt k", 24, 24),
                    ("alt j", 25, 25), ("alt j", 352, 352), ("alt k", 25, 25),
                    ("alt shift k", 24, 25), ("alt shift j", 25, 25),
                    ("alt shift j", 352, 25), ("alt shift k", 25, 25),
                    ("alt l", 37, 37), ("alt h", 30, 30),
                )
            with subtest("boundary behavior and Caps-as-Ctrl still work"):
                steps(
                    ("caps_lock alt shift l", 347, 30),
                    ("ctrl alt j", 352, 30), ("ctrl alt shift k", 0, 30),
                )
        except Exception:
            print(machine.succeed(f"cat {path}; tail -60 /run/user/1000/motion-niri.log"))
            raise
        finally:
            machine.succeed("systemctl stop motion-remap.service")
  '';
}
