# What the proxy core needs around its unit (concord.nix): the system user the kill switch exempts, the kill switch,
# the sops secrets, and the tools run by hand (mihomo-unlock, warp-register, mihomo-android). mihomo itself has no
# service any more: it is only the format and the checker of the iPad's profile (mihomo-android --device ipad).
{
  config,
  lib,
  pkgs,
  hostname,
  secretFiles,
  ...
}:
let
  common = import ./mihomo/common.nix {
    inherit
      config
      lib
      pkgs
      hostname
      secretFiles
      ;
  };
  inherit (common)
    stateDir
    runDir
    renderer
    vlessEntries
    vlessSecretName
    warpRegistered
    warpSecretName
    warpFields
    concordCheck
    ;
  # The phone profile: the same routes and VLESS nodes without the desktop-only keys (base-android.nix).
  phoneBaseFile = pkgs.writeText "mihomo-android-base.json" (
    builtins.toJSON (
      import ./mihomo/base-android.nix {
        inherit lib;
        dashboard = pkgs.metacubexd;
      }
    )
  );
  # The subscription and VLESS nodes live in shared/nodes.yaml, the WARP registration of this host in
  # hosts/nixos.yaml. The host key decrypts both during activation into /run/secrets (tmpfs). glom.yaml stays
  # YubiKey-only.
  # A change of a secret restarts the proxy core.
  restartUnits = [ "concord.service" ];
  nodeSecret = {
    sopsFile = secretFiles.shared.nodes;
    inherit restartUnits;
  };
  hostSecret = {
    sopsFile = secretFiles.hosts.${hostname};
    inherit restartUnits;
  };
  # Registers one device with WARP and stores its MASQUE keys in the secrets file (mihomo/warp-register.nu).
  warpRegister = pkgs.writeNuApplication {
    name = "warp-register";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.curl
      pkgs.usque
      pkgs.sops
    ];
    file = ./mihomo/warp-register.nu;
  };
  # Decrypts the node cache with the YubiKey into tmpfs, so the next start can use it
  # while the subscription is unreachable. Plaintext never touches the disk.
  unlockCache = pkgs.writeNuApplication {
    name = "mihomo-unlock";
    runtimeInputs = [
      pkgs.gnupg
      pkgs.coreutils
    ];
    file = ./mihomo/unlock-cache.nu;
    substitutions = {
      "@stateDir@" = stateDir;
      "@runDir@" = runDir;
    };
  };
  # Renders the phone profile and serves it once over the Wi-Fi with qrcp (mihomo/mihomo-android.nu).
  phoneProfile = pkgs.writeNuApplication {
    name = "mihomo-android";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.iproute2
      pkgs.gnupg
    ];
    file = ./mihomo/mihomo-android.nu;
    substitutions = {
      "@render@" = "${renderer}/bin/mihomo-render";
      "@phoneBase@" = "${phoneBaseFile}";
      "@mihomo@" = "${pkgs.mihomo}/bin/mihomo";
      "@concord@" = lib.getExe pkgs.concord-proxy;
      "@concordCheck@" = "${concordCheck}/bin/concord-check";
      "@qrcp@" = "${pkgs.qrcp}/bin/qrcp";
      "@sops@" = "${pkgs.sops}/bin/sops";
    };
  };
in
{
  environment.systemPackages = [
    unlockCache
    phoneProfile
    warpRegister
  ];
  # The proxy core runs as its own system user, not root. The UID is pinned for the kill
  # switch, which exempts it by UID.
  users.users.mihomo = {
    uid = 982;
    group = "mihomo";
    isSystemUser = true;
    home = stateDir;
  };
  users.groups.mihomo = { };

  # Kill switch: while the proxy core is stopped or crashed, host egress is rejected
  # except loopback, the TUN, tailnet, LAN/multicast, the mihomo user (the core's own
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

  sops.secrets = {
    "v2raya/subscription" = nodeSecret;
  }
  // builtins.listToAttrs (
    map (
      {
        region,
        field,
      }:
      {
        name = vlessSecretName region field;
        value = nodeSecret;
      }
    ) vlessEntries
  )
  // lib.optionalAttrs warpRegistered (
    builtins.listToAttrs (
      map (field: {
        name = warpSecretName field;
        value = hostSecret;
      }) warpFields
    )
  );
}
