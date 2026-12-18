{
  config,
  lib,
  pkgs,
  username,
  ...
}:
let
  cfg = config.services.mac-mini-backup;
  credentialRoot = "/var/lib/nixos-backup";
  credentials = [
    "password:${credentialRoot}/password"
    "ssh-key:${credentialRoot}/ssh-key"
    "known-hosts:${credentialRoot}/known-hosts"
  ];
  repository = "sftp:${username}@mac-mini:/Users/${username}/Backups/nixos-restic";
  home = config.users.users.${username}.home;
  ssh = pkgs.writeNuApplication {
    name = "restic-mac-mini-ssh";
    file = ./mac-mini-backup/ssh.nu;
    substitutions = {
      "@ssh@" = "${pkgs.openssh}/bin/ssh";
      "@proxy@" = "${pkgs.ssh-proxy-mac-mini}/bin/ssh-proxy-mac-mini";
      "@username@" = username;
    };
  };
  sftpOption = "sftp.command=${ssh}/bin/restic-mac-mini-ssh";
  restic = pkgs.writeNuApplication {
    name = "restic-mac-mini";
    file = ./mac-mini-backup/restic.nu;
    substitutions = {
      "@restic@" = "${pkgs.restic}/bin/restic";
      "@repository@" = repository;
      "@sftpOption@" = sftpOption;
    };
  };
  maintenance = pkgs.writeNuApplication {
    name = "nixos-backup";
    runtimeInputs = [ pkgs.coreutils ];
    file = ./mac-mini-backup/maintenance.nu;
    substitutions = {
      "@systemdRun@" = "${pkgs.systemd}/bin/systemd-run";
      "@restic@" = "${restic}/bin/restic-mac-mini";
      "@username@" = username;
      "@credentialRoot@" = credentialRoot;
    };
  };
in
{
  options.services.mac-mini-backup.enable = lib.mkEnableOption "daily Mac mini backups after provisioning and restore verification";

  config = {
    # Keep the manual service available before scheduling. No credentials,
    # repository initialization, or remote writes happen during activation.
    services.restic.backups.mac-mini = {
      inherit repository;
      user = username;
      passwordFile = "%d/password";
      paths = [ home ];
      exclude = [
        "${home}/.cache"
        "${home}/.local/share/Trash"
        "${home}/.local/share/Steam/steamapps"
        "${home}/mnt"
      ];
      extraBackupArgs = [
        "--one-file-system"
        "--exclude-caches"
        "--tag home"
      ];
      extraOptions = [ sftpOption ];
      initialize = false;
      createWrapper = false;
      pruneOpts = [
        "--keep-daily 7"
        "--keep-weekly 4"
        "--keep-monthly 12"
      ];
      runCheck = true;
      # The upstream module embeds this directly in ExecStart; systemd needs
      # %% to pass a literal percent to Restic (a fresh random subset each run).
      checkOpts = [ "--read-data-subset=5%%" ];
      timerConfig =
        if cfg.enable then
          {
            OnCalendar = "daily";
            Persistent = true;
            RandomizedDelaySec = "1h";
          }
        else
          null;
    };

    environment.systemPackages = [ maintenance ];
    systemd = {
      tmpfiles.rules = [ "d ${credentialRoot} 0700 root root -" ];
      services.restic-backups-mac-mini = {
        onFailure = [ "maintenance-alert@%n.service" ];
        serviceConfig = {
          LoadCredential = credentials;
          UMask = "0077";
          NoNewPrivileges = true;
          ProtectSystem = "strict";
          ProtectHome = "read-only";
        };
      };
    };
  };
}
