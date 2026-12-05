# Temporary full GTK fixture trial. Never imported by the default host.
{config, lib, pkgs, username, ...}: let
  pilot = config.services.motion-remap;
  uid = toString config.users.users.${pilot.sessionUser}.uid;
  policy = import ../../pkgs/motion-remap/policy.nix { inherit pkgs; gtkFullTrial = true; };
  worker = "${pkgs.motion-remap}/bin/motion-input-worker ${policy}/remap.toml ${policy}/keys.json ${uid} seat0";
in {
  imports = [./host-pilot.nix];

  # Keep the same one-keyboard sandbox, manual arming, no-grab readiness
  # check, and five-minute deadline. Use the same policy for all three units.
  systemd.services.motion-remap.serviceConfig.ExecStart = lib.mkForce worker;
  systemd.services.motion-remap-check.serviceConfig.ExecStart = lib.mkForce "${worker} --check-ready";
  home-manager.users.${username}.systemd.user.services.motion-remap-focus.Service.ExecStart = lib.mkForce (
    "${pkgs.motion-remap}/bin/motion-focus-probe %t ${policy}/remap.toml ${toString pilot.workerUid}"
  );
}
