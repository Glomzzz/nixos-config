{ pkgs }:
let
  testPkgs = pkgs.extend (import ../../pkgs);
in
testPkgs.testers.runNixOSTest {
  name = "motion-remap-recovery";
  nodes.machine = { pkgs, ... }: let
    python = pkgs.python3.withPackages (p: [p.evdev]);
    policy = import ../../pkgs/motion-remap/policy.nix { inherit pkgs; gtkBoundaries = true; };
    session = pkgs.writeShellScript "motion-test-session" ''
      export NIRI_SOCKET="$XDG_RUNTIME_DIR/niri-fixture.sock"
      ${python}/bin/python3 ${./vm-focus.py} &
      trap 'kill "$!"' EXIT
      for _ in $(seq 1 50); do
        if [ -S "$NIRI_SOCKET" ]; then break; fi
        sleep 0.05
      done
      ${pkgs.motion-remap}/bin/motion-focus-probe "$XDG_RUNTIME_DIR" ${policy}/remap.toml 455
    '';
  in {
    imports = [../../modules/nixos/desktop/motion-remap.nix];
    virtualisation = {
      memorySize = 1024;
      qemu.virtioKeyboard = false;
    };
    boot.kernelModules = ["atkbd"];
    environment.systemPackages = [python pkgs.acl];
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
      gtkBoundaries = true;
    };
    environment.etc."motion-test-events.py".source = ./vm-events.py;
  };

  testScript = ''
    from datetime import timedelta
    from time import sleep
    from typing import Any

    machine.start()
    machine.wait_for_unit("greetd.service")
    machine.wait_until_succeeds("test -S /run/motion-remap-session/lease.sock")
    machine.wait_until_succeeds("test -c /dev/input/motion-remap-keyboard")
    machine.fail("id -nG pilot | tr ' ' '\\n' | grep -Fx input")
    machine.fail("systemctl is-active motion-remap")

    def edge(keys, down):
        assert machine.qmp_client is not None
        arguments: Any = {"events": [
            {"type": "key", "data": {"down": down, "key": {"type": "qcode", "data": key}}}
            for key in keys
        ]}
        machine.qmp_client.send("input-send-event", arguments)

    def observe(device, case, keys, held=0.08):
        path = "/run/motion-test-events"
        machine.succeed(f"rm -f {path}.ready {path}.result")
        machine.succeed(f"systemd-run --collect --quiet python3 /etc/motion-test-events.py {device} {path} {case}")
        machine.wait_until_succeeds(f"test -e {path}.ready", timeout=timedelta(seconds=5))
        edge(keys, True)
        sleep(held)
        edge(reversed(keys), False)
        machine.wait_until_succeeds(f"test -s {path}.result", timeout=timedelta(seconds=5))
        result = machine.succeed(f"cat {path}.result").strip()
        assert result == "ok", result

    unit = "motion-remap.service"
    chord = ["ctrl", "alt", "h"]
    with subtest("udev preserves seat access and restores the uinput group ACL"):
        machine.succeed("setfacl -m u:pilot:rw,g::--- /dev/uinput")
        machine.succeed("getfacl -cp /dev/uinput | grep -Fx 'group::---'")
        machine.succeed("udevadm trigger --action=change --settle /sys/class/misc/uinput")
        machine.succeed("getfacl -cp /dev/uinput | grep -Fx 'group::rw-'")
        machine.succeed("getfacl -cp /dev/uinput | grep -Fx 'user:pilot:rw-'")

    with subtest("preflight succeeds without arming or requiring keys up"):
        edge(["a"], True)
        try:
            machine.succeed("systemctl start motion-remap-check.service")
            machine.fail(f"systemctl is-active {unit}")
        finally:
            edge(["a"], False)
        observe("physical", "plain", ["a"])

    with subtest("manual arming, navigation and a held repeatable key without injected repeats"):
        machine.succeed(f"systemctl start {unit}")
        machine.wait_for_unit(unit)
        observe("output", "plain", ["a"])
        observe("output", "translated", chord, held=0.95)

    with subtest("foreground loss releases an active translation and passes the next chord"):
        observe("output", "revoked", chord, held=0.95)
        observe("output", "passed", chord)

    with subtest("graceful stop releases the physical keyboard"):
        machine.succeed(f"systemctl stop {unit}")
        observe("physical", "plain", ["a"])

    with subtest("SIGKILL releases the keyboard without restart"):
        machine.succeed(f"systemctl start {unit}; systemctl kill --signal=KILL {unit}")
        machine.wait_until_succeeds(f"systemctl is-failed {unit}")
        observe("physical", "plain", ["a"])

    with subtest("watchdog terminates a hung worker"):
        machine.succeed(f"systemctl start {unit}; systemctl kill --signal=STOP {unit}")
        machine.wait_until_succeeds(f"test $(systemctl show {unit} -p Result --value) = watchdog", timeout=timedelta(seconds=8))
        observe("physical", "plain", ["a"])

    with subtest("VT switch revokes the grab"):
        machine.succeed(f"systemctl start {unit}; chvt 2")
        machine.wait_until_succeeds(f"systemctl is-failed {unit}", timeout=timedelta(seconds=8))
        observe("physical", "plain", ["a"])

    with subtest("journal contains only static worker failure messages"):
        # Select the worker process output, not the service manager’s unit messages.
        machine.succeed(
            f"journalctl --sync && journalctl -b _SYSTEMD_UNIT={unit} _UID=455 _TRANSPORT=stdout "
            "--no-pager -o cat > /run/motion-worker-messages && "
            "grep -Fqx 'motion-input-worker: disarmed: input relay (denied)' /run/motion-worker-messages && "
            "! grep -Fqxv 'motion-input-worker: disarmed: input relay (denied)' /run/motion-worker-messages"
        )
  '';
}
