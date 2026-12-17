# Pieces of the proxy core services that mihomo.nix and concord.nix share: the renderer and its inputs, the
# credentials the units load from sops, and the root step that points the system resolver at the TUN. Either
# core renders the same profile from the same secrets; only the unit around it differs.
{
  config,
  lib,
  pkgs,
  hostname,
  secretFiles,
}: let
  nuApplication = import ../../../home/shell/nu-application.nix {
    inherit pkgs;
    nushell = pkgs.nushell;
  };
  stateDir = "/var/lib/mihomo";
  runDir = "/run/mihomo";
  # base.nix, rulesets.nix, render.nu and yubikey.pub are shared with the Mac mini (modules/shared/mihomo).
  shared = ../../../shared/mihomo;
  base = import (shared + "/base.nix") {dashboard = pkgs.metacubexd;};
  baseFile = pkgs.writeText "mihomo-base.json" (builtins.toJSON base);
  # Needs coreutils on PATH: the systemd unit's PATH is minimal, and the script calls mktemp, install and mv.
  renderer = nuApplication {
    name = "mihomo-render";
    runtimeInputs = [pkgs.coreutils];
    file = shared + "/render.nu";
  };
  seeds = import (shared + "/rulesets.nix") {inherit pkgs;};
  # Public encryption subkey of the YubiKey. Encrypting needs only this file;
  # decrypting needs the card (PIN and touch), see mihomo-unlock below.
  yubikeyPub = shared + "/yubikey.pub";
  path = name: config.sops.secrets.${name}.path;
  # VLESS+REALITY inputs: one sops secret per field, vless.<region>.<field> in nixos-secrets.
  vlessRegions = ["hk" "sg" "us"];
  vlessFields = ["host" "port" "uuid" "public_key" "short_id" "sni"];
  vlessEntries = lib.concatMap (region: map (field: {inherit region field;}) vlessFields) vlessRegions;
  vlessSecretName = region: field: "vless/${region}/${field}";
  # Credential and argument names use dashes: vless-hk-public-key.
  vlessCredential = region: field: "vless-${region}-${builtins.replaceStrings ["_"] ["-"] field}";
  vlessLoadCredential = map ({
    region,
    field,
  }: "${vlessCredential region field}:${path (vlessSecretName region field)}")
  vlessEntries;
  vlessArgs = lib.concatMapStringsSep " " ({
    region,
    field,
  }: "--${vlessCredential region field}-file %d/${vlessCredential region field}")
  vlessEntries;
  # Cloudflare WARP (MASQUE) for this host: warp.<hostname>.<field> in its hosts file, written by
  # `warp-register <hostname>`.
  # The secrets are declared only once that registration is in the pinned secrets file, because sops-nix
  # fails activation on a missing key. The check reads key names only; sops keeps them in plain text.
  warpDevice = hostname;
  warpFields = ["private_key" "public_key" "server" "ipv4" "ipv6"];
  warpRegistered =
    (builtins.foldl' (state: line:
      if line == "" || lib.hasPrefix " " line
      then state // {found = state.found || (state.top == "warp:" && line == "    ${warpDevice}:");}
      else state // {top = line;}) {
      top = "";
      found = false;
    } (lib.splitString "\n" (builtins.readFile secretFiles.hosts.${hostname}))).found;
  warpSecretName = field: "warp/${warpDevice}/${field}";
  # Credential and argument names use dashes: warp-private-key.
  warpCredential = field: "warp-${builtins.replaceStrings ["_"] ["-"] field}";
  warpLoadCredential = lib.optionals warpRegistered (map (field: "${warpCredential field}:${path (warpSecretName field)}") warpFields);
  warpArgs = lib.optionalString warpRegistered (lib.concatMapStringsSep " " (field: "--${warpCredential field}-file %d/${warpCredential field}") warpFields);
  # Fails a start, or a phone profile, on anything above `info` in `concord -t`: Concord skips what it does not
  # support with a warning and still runs.
  concordCheck = nuApplication {
    name = "concord-check";
    file = shared + "/concord-check.nu";
  };
  # systemd-resolved sticks to whichever link answered last, so names could drift
  # to the LAN router, which returns no records for AI domains. While mihomo runs,
  # make the TUN DNS preferred for every name. The link and this setting both vanish
  # when the TUN goes away, so DNS returns to the LAN. Failures are ignored, so they
  # never stop mihomo.
  tunDns = nuApplication {
    name = "mihomo-tun-dns";
    file = ./tun-dns.nu;
    substitutions = {
      "@ip@" = "${pkgs.iproute2}/bin/ip";
      "@resolvectl@" = "${pkgs.systemd}/bin/resolvectl";
    };
  };
in {
  inherit
    nuApplication
    stateDir
    runDir
    shared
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
}
