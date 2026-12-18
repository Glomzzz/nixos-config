# mihomo base configuration. render.nu adds the proxies, the proxy groups and the API
# secret at start. The rules and DNS policy below refer to the groups render.nu
# defines (proxy, default, dns-auto, ai).
#
# Shared by NixOS and the Mac mini through the Concord profile builder in modules/shared/mihomo/common.nix.
# `platform` changes only the parts that differ on macOS; the "linux" result is what NixOS has always used.
{
  dashboard,
  platform ? "linux",
}:
let
  darwin = platform == "darwin";

  # Local explicit-proxy listener (sing-box mixed-in). Only the listener-specific
  # rules below match on it; TUN traffic takes the general path.
  mixedPort = 20172;

  # Steam community, store, API and related sites. They are matched by domain before the
  # process rules below, so the Steam client and its web helper send them through the proxy.
  # Content and CDN downloads are not listed here and stay direct (the geosite-steam rule).
  steamProxySuffixes = [
    "steamcommunity.com"
    "steampowered.com"
    "steamgames.com"
    "steam-chat.com"
    "steam-api.com"
    "steamstatic.com"
    "s.team"
    "valvesoftware.com"
    "dota2.com"
  ];
  steamProxyHosts = [
    "steamcommunity-a.akamaihd.net"
    "steamstore-a.akamaihd.net"
  ];
  steamProxyRules =
    map (d: "DOMAIN-SUFFIX,${d},proxy") steamProxySuffixes
    ++ map (h: "DOMAIN,${h},proxy") steamProxyHosts;

  # Steam and the programs it runs, matched by the basename of /proc/<pid>/exe. The names
  # come from the installed Steam, SteamVR and Steam Linux Runtime. `reaper` and `wine`/`wine64`
  # are generic, so any other program with the same basename also goes direct.
  directProcesses = [
    # Steam client and its helpers
    "steam"
    "steamwebhelper"
    "steamerrorreporter"
    "steamsysinfo"
    "steam_monitor"
    "steam-launch-wrapper"
    "streaming_client"
    "gameoverlayui"
    "gamelauncher"
    "reaper"
    "fossilize_replay"
    # Steam Linux Runtime (pressure-vessel)
    "pressure-vessel-wrap"
    "srt-logger"
    "steam-runtime-launcher-service"
    "steam-runtime-steam-remote"
    # SteamVR
    "vrserver"
    "vrmonitor"
    "vrdashboard"
    "vrcompositor-launcher"
    # Gamescope, which Steam launches games under (steam-game-laptop uses it)
    "gamescope"
    "gamescopereaper"
    # Prism Launcher, started through steam-run (the Minecraft java child is not listed)
    "prismlauncher"
    # Games: native Dota 2 and the Proton Wine loader (Deadlock and other Proton games)
    "dota2"
    "wine"
    "wine64"
    # Tailscale's transport keeps its own path. With the TUN carrying IPv6, a proxied tailscaled
    # has its UDP swallowed and the tailnet drops to a relay. The Mac listed it in
    # darwinDirectProcesses for the same reason; both platforms now share this entry.
    "tailscaled"
  ];

  # Mac mini only: its long-lived outbound links keep the direct path they had before mihomo ran there.
  # cloudflared (Homebrew, later Nix) is the Cloudflare Tunnel connector and frpc the frp client;
  # tailscaled is in directProcesses for both platforms.
  darwinDirectProcesses = [
    "cloudflared"
    "frpc"
  ];

  # The home router, which answers for LAN names. The Mac mini's network is 192.168.1.0/24.
  lanResolver = if darwin then "udp://192.168.1.1#DIRECT" else "udp://192.168.50.1#DIRECT";

  # Bilibili cn-hk CDN nodes. GeoIP lists them as mainland, but direct connections
  # time out from this network, so they use the proxy. Extend when other nodes fail
  # the same way.
  proxyCidrs = [
    "103.151.151.0/24"
    "124.238.244.202/32"
  ];

  # Visual Studio / Windows SDK downloads (cargo-xwin). geosite-cn matches this host and sends
  # it direct, where the mainland CDN node stalls mid-transfer. Sent through the proxy instead.
  proxyDomainSuffixes = [ "download.visualstudio.microsoft.com" ];

  # Antigravity (Google's agentic IDE) reaches the proxy through its own loopback listener, not
  # by process name, so no process lookup is needed. Apps send traffic here with HTTPS_PROXY
  # (see the agy function in dotfiles/nushell/functions/agy.nu). Routed to the ai group.
  antigravityPort = 20174;

  # MetaCubeX geo lists. Each file lives under the home directory so the NixOS module
  # can seed it for an offline start. Downloads go through the default group.
  ruleSet = name: behavior: file: {
    type = "http";
    inherit behavior;
    url = "https://raw.githubusercontent.com/MetaCubeX/meta-rules-dat/meta/geo/${file}.list";
    path = "./ruleset/${name}.list";
    format = "text";
    interval = 86400;
    proxy = "default";
  };

  # Anthropic, OpenAI, Google/Gemini and the Antigravity listener exit through the ai group:
  # vless-sg through vless-hk first, then the direct vless-sg-direct backup when that path is
  # unhealthy. Their names resolve through ai as well, so no domestic resolver answers for them.
  aiSets = [
    "geosite-anthropic"
    "geosite-openai"
    "geosite-google-gemini"
    "geosite-google"
  ];
  aiNameserver = [ "https://1.1.1.1/dns-query#ai" ];

  privateCidrs = [
    "0.0.0.0/8"
    "10.0.0.0/8"
    "127.0.0.0/8"
    "169.254.0.0/16"
    "172.16.0.0/12"
    "192.168.0.0/16"
    "224.0.0.0/4"
    "255.255.255.255/32"
  ];
  privateCidrs6 = [
    "::1/128"
    "fc00::/7"
    "fe80::/10"
    "ff00::/8"
  ];

  # Traffic from the local listener goes to the proxy even when a mainland rule would match.
  localRules = set: [ "AND,((IN-PORT,${toString mixedPort}),(RULE-SET,${set})),proxy" ];
in
{
  mixed-port = mixedPort;
  socks-port = 20170;
  port = 20171;
  bind-address = "127.0.0.1";
  listeners = [
    {
      name = "antigravity";
      type = "mixed";
      listen = "127.0.0.1";
      port = antigravityPort;
    }
  ];
  allow-lan = false;
  # IPv6 is captured like IPv4 instead of left outside the TUN (plans/mihomo-ipv6.md). mihomo
  # answers AAAA and takes IPv6 destinations into the same rules; the tun block below gives the TUN
  # its own v6 address so auto-route installs the v6 routes too.
  ipv6 = true;
  # Rule mode only: mihomo's global and direct modes skip every rule below.
  mode = "rule";
  # Temporary: info names the outbound in connection errors. Revert to "warn" after diagnosis.
  # Keep macOS proxy verbosity low. launchd discards raw output; the wrapper records startup status.
  log-level = if darwin then "warning" else "info";
  external-controller = "127.0.0.1:9090";
  # The dashboard is served from the controller at /ui. Browser pages may call the API
  # only from the controller's own origins.
  external-ui = "${dashboard}";
  external-controller-cors = {
    allow-origins = [
      "http://127.0.0.1:9090"
      "http://localhost:9090"
    ];
    allow-private-network = false;
  };
  profile.store-selected = true;

  # macOS names a TUN utunN, chosen by mihomo when device is unset, and Tailscale's is a utunN with no
  # fixed number, so the Mac drops both names. Tailnet traffic stays off the TUN through
  # route-exclude-address 100.64.0.0/10 and the DIRECT rule for it.
  tun =
    builtins.removeAttrs
      {
        enable = true;
        # gVisor handles TCP and UDP in userspace. The mixed stack hands TCP to the kernel, and
        # the NixOS input chain (policy drop) then drops it: UDP passed, no TCP reached mihomo.
        stack = "gvisor";
        device = "mihomo0";
        mtu = 1500;
        # The TUN's own v6 address. Without it mihomo installs no v6 routes at all, however
        # auto-route is set, and the host's router-advertised address keeps talking to the internet
        # outside every rule below.
        inet6-address = [ "fdfe:dcba:9876::1/126" ];
        auto-route = true;
        # Off: with auto-redirect, mihomo 1.19.33 fails at start ("netlink receive: file exists")
        # when it builds its nftables address sets, and the TUN never comes up. auto-route alone
        # still captures all traffic.
        auto-redirect = false;
        # Keep on. Off, DIRECT dials to 223.5.5.5 failed with "reject loopback connection": the
        # TUN captured the unbound sockets. The flip errors ("no such device", "no route to host")
        # are a separate problem, not solved by turning this off.
        auto-detect-interface = true;
        dns-hijack = [ "any:53" ];
        strict-route = false;
        # Local, tailnet and IPv6-only ranges stay off the TUN, as in sing-box.
        route-exclude-address = [
          "127.0.0.0/8"
          "10.0.0.0/8"
          "172.16.0.0/12"
          "192.168.0.0/16"
          "169.254.0.0/16"
          "100.64.0.0/10"
          "224.0.0.0/4"
        ]
        ++ [
          "::1/128"
          "fc00::/7"
          "fe80::/10"
          "ff00::/8"
          "fd7a:115c:a1e0::/48"
        ];
        exclude-interface = [ "tailscale0" ];
      }
      (
        if darwin then
          [
            "device"
            "exclude-interface"
          ]
        else
          [ ]
      );

  sniffer = {
    enable = true;
    parse-pure-ip = true;
    # Recover the domain of connections that carry one (TLS SNI, HTTP host, QUIC) for rule
    # matching. With redir-host there is no fake-IP mapping, so this is the only domain source.
    # The connection keeps its destination address.
    override-destination = false;
    sniff = {
      TLS.ports = [
        443
        8443
      ];
      HTTP.ports = [
        80
        "8080-8880"
      ];
      QUIC.ports = [ 443 ];
    };
  };

  dns = {
    enable = true;
    # AAAA from the same resolvers that answer A. Without this, mihomo hands applications no v6
    # address to leak, which only hides the problem: a client with its own DoH still gets one.
    ipv6 = true;
    # Real addresses, so geoip-cn and the proxyCidrs rules see the destination an
    # application actually uses. Fake-IP made every unlisted mainland site look foreign.
    enhanced-mode = "redir-host";
    # Everything else resolves through dns-auto: the VLESS pool, with the subscription pool as fallback.
    nameserver = [ "https://1.1.1.1/dns-query#dns-auto" ];
    # Node domains and direct connections resolve through AliDNS, sent direct. "system"
    # would loop: resolv.conf points at systemd-resolved, which sends every name back here.
    proxy-server-nameserver = [ "https://223.5.5.5/dns-query#DIRECT" ];
    direct-nameserver = [ "https://223.5.5.5/dns-query#DIRECT" ];
    nameserver-policy =
      builtins.listToAttrs (
        map (set: {
          name = "rule-set:${set}";
          value = aiNameserver;
        }) aiSets
      )
      // {
        # Two resolvers, queried in parallel with the first answer used. AliDNS goes direct; the
        # proxy resolver answers while a DIRECT dial fails during a default-interface change
        # ("dial DIRECT ... 223.5.5.5:443: no route to host" in the mihomo journal).
        "rule-set:geosite-cn" = [
          "https://223.5.5.5/dns-query#DIRECT"
          "https://1.1.1.1/dns-query#dns-auto"
        ];
        # Steam and Valve domains resolve through AliDNS, sent direct. mihomo cannot tell Steam's
        # queries apart by process: systemd-resolved relays every query from the host.
        "rule-set:geosite-steam" = [ "https://223.5.5.5/dns-query#DIRECT" ];
        # The Skillw API relays (api.skillw.com, sub2api.skillw.com): resolve through dns-auto, never
        # through skillw-api. That group starts with DIRECT, and 1.1.1.1 does not answer direct from this
        # network: until its health check fails (about three minutes after a restart) every lookup of
        # these names timed out, which surfaced as EAI_AGAIN in the clients.
        "+.skillw.com" = [ "https://1.1.1.1/dns-query#dns-auto" ];
        # LAN names: the home router, sent direct.
        "+.local" = [ lanResolver ];
        "+.lan" = [ lanResolver ];
        "+.home.arpa" = [ lanResolver ];
      }
      # Tailnet names: systemd-resolved routes ts.net to the tailscale link, so no loop. macOS sends
      # ts.net lookups straight to MagicDNS (100.100.100.100) through its own resolver entry; that
      # address is outside the TUN, so those queries never reach mihomo there.
      // (if darwin then { } else { "+.ts.net" = [ "system" ]; });
  };

  # Private hostnames behind the Mac mini's Cloudflare Tunnel, reached through the WARP node when it carries a
  # Zero Trust team identity. Public DNS answers these names with the LAN address (192.168.1.4), which the TUN
  # excludes, so mihomo resolves them through Cloudflare Gateway inside the tunnel instead; Gateway answers with
  # an address in 172.64.128.0/20 that the tunnel serves. render.nu turns this into a DNS policy for each domain
  # and DOMAIN-SUFFIX and IP-CIDR rules to warp, placed right after the tailnet DIRECT rules (100.64.0.0/12 and
  # 100.96.0.0/12, Cloudflare's own system routes, overlap Tailscale and never go to warp). It removes the key in
  # every case, as mihomo does not know it, and adds nothing when there is no warp node. New private hosts go
  # under route.glomzzz.com, as tunnel hostname routes with a DNS-only A record to their LAN address.
  x-warp-routes = {
    domains = [ "route.glomzzz.com" ];
    cidrs = [ "172.64.128.0/20" ];
    # Gateway's resolvers inside the WARP tunnel; TCP, as mihomo dials TCP through a proxy reliably.
    nameservers = [
      "tcp://172.64.36.1"
      "tcp://172.64.36.2"
    ];
  };

  rule-providers = {
    geosite-openai = ruleSet "geosite-openai" "domain" "geosite/openai";
    geosite-anthropic = ruleSet "geosite-anthropic" "domain" "geosite/anthropic";
    geosite-google-gemini = ruleSet "geosite-google-gemini" "domain" "geosite/google-gemini";
    geosite-google = ruleSet "geosite-google" "domain" "geosite/google";
    geosite-geolocation-not-cn =
      ruleSet "geosite-geolocation-not-cn" "domain"
        "geosite/geolocation-!cn";
    geosite-cn = ruleSet "geosite-cn" "domain" "geosite/cn";
    geosite-steam = ruleSet "geosite-steam" "domain" "geosite/steam";
    geoip-hk = ruleSet "geoip-hk" "ipcidr" "geoip/hk";
    geoip-mo = ruleSet "geoip-mo" "ipcidr" "geoip/mo";
    geoip-cn = ruleSet "geoip-cn" "ipcidr" "geoip/cn";
  };

  # First match wins. The order follows sing-box route rules, so the same traffic is
  # selected in the same order.
  rules = [
    "PROCESS-NAME,nix-daemon,DIRECT"
    "IP-CIDR,100.64.0.0/10,DIRECT,no-resolve"
    "IP-CIDR6,fd7a:115c:a1e0::/48,DIRECT,no-resolve"
  ]
  ++ steamProxyRules
  ++ map (name: "PROCESS-NAME,${name},DIRECT") (
    directProcesses ++ (if darwin then darwinDirectProcesses else [ ])
  )
  ++ map (set: "RULE-SET,${set},ai") aiSets
  ++ map (cidr: "IP-CIDR,${cidr},DIRECT,no-resolve") privateCidrs
  ++ map (cidr: "IP-CIDR6,${cidr},DIRECT,no-resolve") privateCidrs6
  ++ [
    "DOMAIN-SUFFIX,local,DIRECT"
    "DOMAIN-SUFFIX,lan,DIRECT"
    "DOMAIN-SUFFIX,home.arpa,DIRECT"
    "DOMAIN-SUFFIX,ts.net,DIRECT"
    "DOMAIN-REGEX,^[^.]+$,DIRECT"
    # Remaining Steam and Valve domains (content and CDN downloads) go direct. Matches
    # connections whose domain is sniffed or known from DNS, as the process rules cannot.
    "RULE-SET,geosite-steam,DIRECT"
  ]
  ++ [ "IN-NAME,antigravity,ai" ]
  # The Skillw API relays, both under skillw.com and served through Cloudflare. A fixed-order
  # fallback group (DIRECT, vless-hk, vless-sg, subscription), so a long streaming response never
  # rides a url-test group that reswitches. DIRECT is first, and the proxies take over when its health
  # check fails: the name has timed out direct from this network before.
  ++ [ "DOMAIN-SUFFIX,skillw.com,skillw-api" ]
  ++ localRules "geosite-geolocation-not-cn"
  ++ map (cidr: "IP-CIDR,${cidr},proxy,no-resolve") proxyCidrs
  ++ map (d: "DOMAIN-SUFFIX,${d},proxy") proxyDomainSuffixes
  ++ [
    "RULE-SET,geosite-cn,DIRECT"
  ]
  ++ localRules "geoip-hk"
  ++ localRules "geoip-mo"
  ++ [
    "RULE-SET,geoip-cn,DIRECT"
    "MATCH,proxy"
  ];
}
