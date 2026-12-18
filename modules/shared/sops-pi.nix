# Values both hosts decrypt with their own SSH host key: the model API keys behind pi's providers
# and the GitHub read token. sops-nix decrypts them at activation, so neither host needs the YubiKey
# for pi or for flake updates. nixos-secrets keeps them in shared/apikey.yaml and shared/token.yaml.
#
# The renderer wants one document, so sops.templates re-assembles the keys section it already read
# from users/glom.yaml into /run/secrets/pi/apikey.json. sops-nix splits nested keys on "/", which is
# why each secret's name is its path in apikey.yaml.
{
  config,
  lib,
  secretFiles,
  username,
  ...
}:
let
  keyNames = [
    "skillw"
    "s2a-cld"
    "s2a-agy"
    "s2a-mnm"
    "s2a-opg"
    "s2a-oai"
  ];
  urlNames = [
    "skillw"
    "sub2api"
  ];
  fromApiKey = {
    sopsFile = secretFiles.shared.apikey;
    format = "yaml";
    owner = username;
    mode = "0400";
  };
in
{
  sops.secrets =
    lib.genAttrs (map (name: "pi/keys/${name}") keyNames) (_: fromApiKey)
    // lib.genAttrs (map (name: "pi/base_urls/${name}") urlNames) (_: fromApiKey)
    // {
      "nix/github-read-token" = {
        sopsFile = secretFiles.shared.token;
        format = "yaml";
        key = "github/read_token";
        owner = username;
        mode = "0400";
      };
    };

  sops.templates."pi/apikey.json" = {
    path = "/run/secrets/pi/apikey.json";
    owner = username;
    mode = "0400";
    content = builtins.toJSON {
      keys = lib.genAttrs keyNames (name: config.sops.placeholder."pi/keys/${name}");
      base_urls = lib.genAttrs urlNames (name: config.sops.placeholder."pi/base_urls/${name}");
    };
  };
}
