{
  lib,
  pkgs,
  ...
}: let
  nuApplication = import ../../home/shell/nu-application.nix {
    inherit pkgs;
    nushell = pkgs.nushell;
  };
  # Approved current home connections, not every interface with an RFC1918 IP.
  homeProfiles = [
    "77cdd16f-65e8-4dec-80cc-72ceb2b1700b" # home Wi-Fi 2.4 GHz: sudo connect-me
    "da787781-5e46-43f9-b083-cea4b5f48533" # home Wi-Fi 5 GHz: sudo connect-me_5G
    "72d3039f-b16e-3e34-8f8c-450eea674357" # Wired connection 1 (home adapter)
    "3de52b45-b0a6-4271-a1d0-03b956fb002b" # GoJonnyGoGo Wi-Fi (192.168.1.0/24)
  ];
  reconcile = nuApplication {
    name = "reconcile-home-firewall";
    file = ../../../scripts/sync-home-firewall.nu;
  };
  sync = nuApplication {
    name = "sync-home-firewall";
    runtimeInputs = [pkgs.util-linux];
    file = ./sync-home-firewall.nu;
    substitutions = {
      "@reconcile@" = "${reconcile}/bin/reconcile-home-firewall";
      "@nmcli@" = "${pkgs.networkmanager}/bin/nmcli";
      "@nft@" = "${pkgs.nftables}/bin/nft";
      "@profiles@" = lib.concatMapStringsSep " " (uuid: "\"${uuid}\"") homeProfiles;
    };
  };
  dispatcher = nuApplication {
    name = "home-firewall-dispatcher";
    file = ./home-firewall-dispatcher.nu;
    substitutions = {"@sync@" = "${sync}/bin/sync-home-firewall";};
  };

in {
  networking = {
    networkmanager = {
      enable = true;
      dispatcherScripts = [
        {source = "${dispatcher}/bin/home-firewall-dispatcher";}
        {
          source = "${dispatcher}/bin/home-firewall-dispatcher";
          type = "pre-down";
        }
      ];
    };
    nftables = {
      enable = true;
      tables.nixos-fw.content = ''
        set home-lan-interfaces {
          type ifname
          comment "Active explicitly approved NetworkManager home profiles"
        }
      '';
    };
    firewall = {
      enable = true;
      backend = "nftables";
      checkReversePath = "loose";

      # Module port openings must not apply on arbitrary laptop networks.
      allowedTCPPorts = lib.mkForce [];
      allowedTCPPortRanges = lib.mkForce [];
      allowedUDPPorts = lib.mkForce [];
      allowedUDPPortRanges = lib.mkForce [];
    };

    # Preserve DHCP, VPN, and split-DNS data instead of fixed public resolvers.
    nameservers = [];
  };

  services.resolved.enable = true;

  systemd = {
    services.home-firewall-sync = {
      description = "Reconcile approved home-LAN firewall interfaces";
      wants = ["NetworkManager.service"];
      after = ["NetworkManager.service" "nftables.service"];
      wantedBy = ["multi-user.target"];
      onFailure = ["maintenance-alert@%n.service"];
      serviceConfig = {
        Type = "oneshot";
        ExecStart = "${sync}/bin/sync-home-firewall";
      };
    };
    # Reload starts with an empty set. Reconcile afterward (or on the fallback
    # timer), never persist an old interface approval through a ruleset reload.
    services.nftables.serviceConfig.ExecReload = lib.mkAfter [
      "${pkgs.systemd}/bin/systemctl --no-block start home-firewall-sync.service"
    ];
    timers.home-firewall-sync = {
      wantedBy = ["timers.target"];
      timerConfig = {
        OnBootSec = "30s";
        OnUnitActiveSec = "1min";
      };
    };
  };
}
