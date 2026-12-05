{
  config,
  lib,
  pkgs,
  secretFiles,
  ...
}: let
  nuApplication = import ../../home/shell/nu-application.nix {
    inherit pkgs;
    nushell = pkgs.nushell;
  };
  mountPoint = "${config.home.homeDirectory}/mnt/mac-mini";
  credentials = import ../../home/programs/dev/credentials/package.nix {
    inherit pkgs;
    secretsFile = secretFiles.users.${config.home.username};
  };

  macMiniSmbMount = nuApplication {
    name = "mac-mini-smb-mount";
    runtimeInputs = with pkgs; [
      coreutils
      iproute2
      libressl.nc
      glibc.getent
      tailscale
      rclone
      util-linux
    ];
    file = ./mac-mini-smb/mount.nu;
    substitutions = {
      "@mountPoint@" = mountPoint;
      "@fusermount3@" = "/run/wrappers/bin/fusermount3";
    };
  };

  macMiniConnect = nuApplication {
    name = "mac-mini-connect";
    runtimeInputs = with pkgs; [
      coreutils
      findutils
      systemd
      util-linux
      wol
    ];
    file = ./mac-mini-smb/connect.nu;
    substitutions = {
      "@mountPoint@" = mountPoint;
      "@unlock@" = "${credentials}/bin/user-credentials";
    };
  };

  macMiniDisconnect = nuApplication {
    name = "mac-mini-disconnect";
    runtimeInputs = [pkgs.systemd];
    file = ./mac-mini-smb/disconnect.nu;
    substitutions = {"@unlock@" = "${credentials}/bin/user-credentials";};
  };
in {
  home.packages = [
    macMiniConnect
    macMiniDisconnect
  ];

  systemd.user.services.mac-mini-smb = {
    Unit = {
      Description = "mac-mini SMB mount";
    };
    Service = {
      Type = "simple";
      LoadCredential = ["smb.json:%t/nixos-credentials/mac-mini-smb.json"];
      UMask = "0077";
      ExecStart = "${macMiniSmbMount}/bin/mac-mini-smb-mount";
      ExecStopPost = "-/run/wrappers/bin/fusermount3 -u -z ${mountPoint}";
      KillMode = "mixed";
      Restart = "on-failure";
      RestartSec = "5s";
      TimeoutStopSec = "8s";
    };
  };
}
