# Pieces of the proxy core that proxy-support.nix and concord.nix share: the renderer and its inputs, the credentials the
# unit loads from sops, and the root step that points the system resolver at the TUN.
{
  config,
  lib,
  pkgs,
  hostname,
  secretFiles,
}:
let
  # Shared with the Mac mini: the renderer, the rule lists, the secret names and the base profile
  # (modules/shared/mihomo/common.nix).
  proxy = import ../../../shared/mihomo/common.nix { inherit lib pkgs; };
  inherit (proxy)
    stateDir
    gpgRecipient
    renderer
    seeds
    yubikeyPub
    vlessEntries
    vlessSecretName
    vlessCredential
    concordCheck
    ;
  runDir = "/run/mihomo";
  base = proxy.base "linux";
  baseFile = pkgs.writeText "mihomo-base.json" (builtins.toJSON base);
  path = name: config.sops.secrets.${name}.path;
  vlessLoadCredential = map (
    {
      region,
      field,
    }:
    "${vlessCredential region field}:${path (vlessSecretName region field)}"
  ) vlessEntries;
  vlessArgs = lib.concatMapStringsSep " " (
    {
      region,
      field,
    }:
    "--${vlessCredential region field}-file %d/${vlessCredential region field}"
  ) vlessEntries;
  # Cloudflare WARP (MASQUE) for this host: warp.<hostname>.<field> in its hosts file, written by
  # `warp-register <hostname>`.
  # The secrets are declared only once that registration is in the pinned secrets file, because sops-nix
  # fails activation on a missing key. The check reads key names only; sops keeps them in plain text.
  warpDevice = hostname;
  warpFields = [
    "private_key"
    "public_key"
    "server"
    "ipv4"
    "ipv6"
  ];
  warpRegistered =
    (builtins.foldl'
      (
        state: line:
        if line == "" || lib.hasPrefix " " line then
          state // { found = state.found || (state.top == "warp:" && line == "    ${warpDevice}:"); }
        else
          state // { top = line; }
      )
      {
        top = "";
        found = false;
      }
      (lib.splitString "\n" (builtins.readFile secretFiles.hosts.${hostname}))
    ).found;
  warpSecretName = field: "warp/${warpDevice}/${field}";
  # Credential and argument names use dashes: warp-private-key.
  warpCredential = field: "warp-${builtins.replaceStrings [ "_" ] [ "-" ] field}";
  warpLoadCredential = lib.optionals warpRegistered (
    map (field: "${warpCredential field}:${path (warpSecretName field)}") warpFields
  );
  warpArgs = lib.optionalString warpRegistered (
    lib.concatMapStringsSep " " (
      field: "--${warpCredential field}-file %d/${warpCredential field}"
    ) warpFields
  );
  # systemd-resolved sticks to whichever link answered last, so names could drift
  # to the LAN router, which returns no records for AI domains. While mihomo runs,
  # make the TUN DNS preferred for every name. The link and this setting both vanish
  # when the TUN goes away, so DNS returns to the LAN. Failures are ignored, so they
  # never stop mihomo.
  tunDns = pkgs.writeNuApplication {
    name = "mihomo-tun-dns";
    file = ./tun-dns.nu;
    substitutions = {
      "@ip@" = "${pkgs.iproute2}/bin/ip";
      "@resolvectl@" = "${pkgs.systemd}/bin/resolvectl";
    };
  };
in
{
  inherit
    stateDir
    runDir
    gpgRecipient
    base
    baseFile
    renderer
    seeds
    yubikeyPub
    path
    vlessEntries
    vlessSecretName
    vlessLoadCredential
    vlessArgs
    warpRegistered
    warpSecretName
    warpFields
    warpLoadCredential
    warpArgs
    tunDns
    concordCheck
    ;
  inherit (proxy) concordExtra concordBaseFile;
}
