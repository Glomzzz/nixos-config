{
  config,
  pkgs,
  username,
  ...
}: let
  nuApplication = import ../../home/shell/nu-application.nix {
    inherit pkgs;
    nushell = pkgs.nushell;
  };
  uid = toString config.users.users.${username}.uid;
  runtime = "/run/user/${uid}";
  alert = nuApplication {
    name = "maintenance-failure-alert";
    runtimeInputs = [pkgs.libnotify pkgs.coreutils];
    file = ./maintenance-failure-alert.nu;
    substitutions = {"@runtime@" = runtime;};
  };
in {
  # Original failures remain in the system journal even without a desktop.
  systemd.services."maintenance-alert@" = {
    description = "Desktop notification for failed maintenance unit %i";
    environment.DBUS_SESSION_BUS_ADDRESS = "unix:path=${runtime}/bus";
    serviceConfig = {
      Type = "oneshot";
      User = username;
      ExecStart = "${alert}/bin/maintenance-failure-alert %i";
      NoNewPrivileges = true;
      ProtectSystem = "strict";
      ProtectHome = true;
    };
  };
}
