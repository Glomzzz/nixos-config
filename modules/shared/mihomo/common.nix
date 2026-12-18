# What the proxy core modules compute the same way on NixOS (modules/nixos/services/mihomo/common.nix) and on
# the Mac mini (modules/darwin/mihomo.nix and concord.nix): the renderer and its inputs, the names of the
# sops secrets the renderer reads, and the Concord profile built from the base profile. How a unit hands the
# secrets to the renderer (systemd credentials, or files launchd's root job reads) stays in each platform's module.
{
  lib,
  pkgs,
}:
let
  concordExtra = import ./concord-extra.nix { inherit lib; };

  # The subscription, and the VLESS+REALITY inputs: one sops secret per field, vless/<region>/<field> in
  # nixos-secrets (shared/nodes.yaml).
  subscription = "v2raya/subscription";
  vlessRegions = [
    "hk"
    "sg"
    "us"
  ];
  vlessFields = [
    "host"
    "port"
    "uuid"
    "public_key"
    "short_id"
    "sni"
  ];
  vlessEntries = lib.concatMap (
    region: map (field: { inherit region field; }) vlessFields
  ) vlessRegions;
  vlessSecretName = region: field: "vless/${region}/${field}";
  # Credential and argument names use dashes: vless-hk-public-key.
  vlessCredential = region: field: "vless-${region}-${builtins.replaceStrings [ "_" ] [ "-" ] field}";
in
{
  inherit
    concordExtra
    subscription
    vlessEntries
    vlessSecretName
    vlessCredential
    ;

  # The clash secret and the encrypted node cache live here on both platforms, and outlive a core switch.
  stateDir = "/var/lib/mihomo";

  # Public encryption subkey of the YubiKey. Encrypting needs only this file; decrypting needs the card
  # (PIN and touch).
  yubikeyPub = ./yubikey.pub;
  gpgRecipient = "33563CF7FB3FA0495B923B61267A09581BF0FA83";

  # The desktop profile before render.nu adds the proxies, the groups and the API secret.
  base =
    platform:
    import ./base.nix {
      dashboard = pkgs.metacubexd;
      inherit platform;
    };
  seeds = import ./rulesets.nix { inherit pkgs; };

  # Needs coreutils on PATH: a service's PATH is minimal, and the script calls mktemp, install and mv.
  renderer = pkgs.writeNuApplication {
    name = "mihomo-render";
    runtimeInputs = [ pkgs.coreutils ];
    file = ./render.nu;
  };
  # Fails a start, or a phone profile, on anything above `info` in `concord -t`: Concord skips what it does not
  # support with a warning and still runs.
  concordCheck = pkgs.writeNuApplication {
    name = "concord-check";
    file = ./concord-check.nu;
  };

  # Every secret the renderer reads from nodes.yaml.
  nodeSecretNames = [
    subscription
  ]
  ++ map (
    {
      region,
      field,
    }:
    vlessSecretName region field
  ) vlessEntries;
  # The renderer's secret-file arguments, for a unit that can name the files directly (path maps a secret name
  # to its decrypted file).
  secretFileArgs =
    path:
    [
      "--subscription-file"
      (path subscription)
    ]
    ++ lib.concatMap (
      {
        region,
        field,
      }:
      [
        "--${vlessCredential region field}-file"
        (path (vlessSecretName region field))
      ]
    ) vlessEntries;

  # The profile Concord starts from: the base, the typed extras and the free-form keys merged over it.
  concordBaseFile =
    {
      base,
      extra,
      profile,
    }:
    pkgs.writeText "concord-base.json" (
      builtins.toJSON (lib.recursiveUpdate (concordExtra.extend base extra) profile)
    );
}
