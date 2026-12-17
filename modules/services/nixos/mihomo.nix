{
  config,
  lib,
  pkgs,
  hostname,
  secretFiles,
  username,
  ...
}: let
  common = import ./mihomo/common.nix {inherit config lib pkgs hostname secretFiles;};
  inherit (common) nuApplication stateDir runDir shared baseFile renderer seeds yubikeyPub path vlessEntries vlessSecretName vlessLoadCredential vlessArgs warpRegistered warpSecretName warpFields warpLoadCredential warpArgs tunDns concordCheck;
  # The phone profile: the same routes and VLESS nodes without the desktop-only keys (base-android.nix).
  phoneBaseFile = pkgs.writeText "mihomo-android-base.json" (builtins.toJSON (import ./mihomo/base-android.nix {
    inherit lib;
    dashboard = pkgs.metacubexd;
  }));
  # The subscription and VLESS nodes live in shared/nodes.yaml, the WARP registration of this host in
  # hosts/nixos.yaml. The host key decrypts both during activation into /run/secrets (tmpfs). glom.yaml stays
  # YubiKey-only.
  # Only the selected core's unit restarts on a secret change: restarting the other would start it and stop this one.
  restartUnits = ["${config.services.proxyCore}.service"];
  nodeSecret = {
    sopsFile = secretFiles.shared.nodes;
    inherit restartUnits;
  };
  hostSecret = {
    sopsFile = secretFiles.hosts.${hostname};
    inherit restartUnits;
  };
  # Registers one device with WARP and stores its MASQUE keys in the secrets file (scripts/warp-register.nu).
  warpRegister = nuApplication {
    name = "warp-register";
    runtimeInputs = [pkgs.coreutils pkgs.curl pkgs.usque pkgs.sops];
    file = ../../../scripts/warp-register.nu;
  };
  # Decrypts the node cache with the YubiKey into tmpfs, so the next start can use it
  # while the subscription is unreachable. Plaintext never touches the disk.
  unlockCache = nuApplication {
    name = "mihomo-unlock";
    runtimeInputs = [pkgs.gnupg pkgs.coreutils];
    file = ./mihomo/unlock-cache.nu;
    substitutions = {
      "@stateDir@" = stateDir;
      "@runDir@" = runDir;
    };
  };
  # Renders the phone profile and serves it once over the Wi-Fi with qrcp (scripts/mihomo-android.nu).
  phoneProfile = nuApplication {
    name = "mihomo-android";
    runtimeInputs = [pkgs.coreutils pkgs.iproute2 pkgs.gnupg];
    file = ../../../scripts/mihomo-android.nu;
    substitutions = {
      "@render@" = "${renderer}/bin/mihomo-render";
      "@phoneBase@" = "${phoneBaseFile}";
      "@mihomo@" = "${pkgs.mihomo}/bin/mihomo";
      "@concord@" = lib.getExe pkgs.concord;
      "@concordCheck@" = "${concordCheck}/bin/concord-check";
      "@qrcp@" = "${pkgs.qrcp}/bin/qrcp";
      "@sops@" = "${pkgs.sops}/bin/sops";
    };
  };
in {
  environment.systemPackages = [unlockCache phoneProfile warpRegister];
  # mihomo runs as its own system user, not root. The UID is pinned for the kill
  # switch, which exempts it by UID.
  users.users.mihomo = {
    uid = 982;
    group = "mihomo";
    isSystemUser = true;
    home = stateDir;
  };
  users.groups.mihomo = {};

  # Kill switch: while mihomo is stopped or crashed, host egress is rejected
  # except loopback, the TUN, tailnet, LAN/multicast, the mihomo user (its own
  # dialers), and root (tailscaled, nix-daemon). The exemption is by UID, not
  # cgroup: a cgroup path does not exist until its unit starts, and a missing path
  # would make the whole nftables ruleset fail to load at boot.
  networking.nftables.tables.mihomo-killswitch = {
    family = "inet";
    content = ''
      chain output {
        type filter hook output priority filter; policy accept;
        oifname { "lo", "mihomo0", "tailscale0" } accept
        meta skuid 0 accept
        meta skuid ${toString config.users.users.mihomo.uid} accept
        ip daddr { 10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16, 169.254.0.0/16, 100.64.0.0/10, 224.0.0.0/4, 255.255.255.255 } accept
        ip6 daddr { fc00::/7, fe80::/10, ff00::/8 } accept
        reject with icmpx type admin-prohibited
      }
    '';
  };

  sops.secrets =
    {"v2raya/subscription" = nodeSecret;}
    // builtins.listToAttrs (map ({
        region,
        field,
      }: {
        name = vlessSecretName region field;
        value = nodeSecret;
      })
      vlessEntries)
    // lib.optionalAttrs warpRegistered (builtins.listToAttrs (map (field: {
        name = warpSecretName field;
        value = hostSecret;
      })
      warpFields));

  # Rule lists live in the state directory. Each seed is copied only when its file is
  # missing, so mihomo's own updates are never overwritten.
  systemd.tmpfiles.rules =
    ["d ${stateDir}/ruleset 0750 mihomo mihomo -"]
    ++ lib.mapAttrsToList (name: seed: "C ${stateDir}/ruleset/${name}.list 0644 mihomo mihomo - ${seed}") seeds;

  systemd.services.mihomo = {
    description = "mihomo proxy";
    wantedBy = lib.optional (config.services.proxyCore == "mihomo") "multi-user.target";
    # Both cores bind the same listeners and the same TUN device.
    conflicts = ["concord.service"];
    wants = ["network-online.target"];
    after = ["network-online.target"];
    # The dashboard lives in the Nix store, outside the home directory, so mihomo
    # serves it only through SAFE_PATHS.
    environment.SAFE_PATHS = "${pkgs.metacubexd}";
    # Keep retrying at boot until the subscription is reachable; never give up.
    startLimitIntervalSec = 0;
    serviceConfig = {
      User = "mihomo";
      Group = "mihomo";
      LoadCredential = ["subscription:${path "v2raya/subscription"}"] ++ vlessLoadCredential ++ warpLoadCredential;
      ExecStartPre = [
        "${renderer}/bin/mihomo-render --base ${baseFile} --subscription-file %d/subscription ${vlessArgs} ${warpArgs} --clash-secret-file ${stateDir}/clash-secret --cache-file ${stateDir}/nodes.gpg --unlocked-file ${runDir}/unlocked-nodes.json --gpg ${pkgs.gnupg}/bin/gpg --gpg-home ${runDir}/gnupg --gpg-keyring ${yubikeyPub} --gpg-recipient 33563CF7FB3FA0495B923B61267A09581BF0FA83 --output ${runDir}/config.json"
        "${lib.getExe pkgs.mihomo} -t -d ${stateDir} -f ${runDir}/config.json"
      ];
      ExecStart = "${lib.getExe pkgs.mihomo} -d ${stateDir} -f ${runDir}/config.json";
      # Runs as root ("+") after start, once the TUN exists.
      ExecStartPost = ["+${tunDns}/bin/mihomo-tun-dns"];
      StateDirectory = "mihomo";
      StateDirectoryMode = "0700";
      # Keep the last rendered configuration across restarts (tmpfs, cleared at reboot).
      RuntimeDirectory = "mihomo";
      RuntimeDirectoryMode = "0700";
      RuntimeDirectoryPreserve = "yes";
      # The TUN and its routes need CAP_NET_ADMIN; nothing else is required.
      AmbientCapabilities = ["CAP_NET_ADMIN"];
      CapabilityBoundingSet = ["CAP_NET_ADMIN"];
      Restart = "on-failure";
      RestartSec = "30s";
      UMask = "0077";
      LimitCORE = 0;
    };
  };

  # Permit this local user to control only the proxy service.
  security.polkit.extraConfig = ''
    polkit.addRule(function(action, subject) {
      if (action.id === "org.freedesktop.systemd1.manage-units"
          && subject.user === ${builtins.toJSON username}
          && subject.active && subject.local
          && typeof action.lookup === "function"
          && action.lookup("unit") === "mihomo.service"
          && ["start", "stop", "restart"].indexOf(action.lookup("verb")) !== -1) {
        return polkit.Result.YES;
      }
    });
  '';
}
