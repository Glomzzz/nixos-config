# Both clients use full provider IDs, even with the older private flake pin.
{
  config,
  lib,
  secretFiles,
  username,
  ...
}:
let
  apiFile = secretFiles.shared.apikey;
  # SOPS leaves field names visible. Drop the legacy branch once all pins use providers.
  byProvider = builtins.elem "providers:" (lib.splitString "\n" (builtins.readFile apiFile));
  legacyKeyNames = {
    sub2api-claude = "s2a-cld";
    sub2api-antigravity = "s2a-agy";
    sub2api-minimax = "s2a-mnm";
    sub2api-opencode-go = "s2a-opg";
    sub2api-openai = "s2a-oai";
  };
  keys = {
    skillw = "providers/skillw/api_key";
    sub2api-claude = "providers/sub2api/api_keys/claude";
    sub2api-antigravity = "providers/sub2api/api_keys/antigravity";
    sub2api-minimax = "providers/sub2api/api_keys/minimax";
    sub2api-opencode-go = "providers/sub2api/api_keys/opencode_go";
    sub2api-openai = "providers/sub2api/api_keys/openai";
  };
  urls = {
    skillw = "providers/skillw/base_url";
    sub2api = "providers/sub2api/base_url";
  };
  install =
    group:
    lib.mapAttrs' (
      name: key:
      let
        path = "pi/${group}/${name}";
      in
      lib.nameValuePair path {
        sopsFile = apiFile;
        format = "yaml";
        key = if byProvider then key else "pi/${group}/${legacyKeyNames.${name} or name}";
        owner = username;
        mode = "0400";
      }
    );
  placeholders = group: lib.mapAttrs (name: _: config.sops.placeholder."pi/${group}/${name}");
in
{
  sops.secrets =
    install "keys" keys
    // install "base_urls" urls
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
      keys = placeholders "keys" keys;
      base_urls = placeholders "base_urls" urls;
    };
  };
}
