# Only the profile names are needed at activation. pi-render-secrets refreshes
# their contents and /model menus from the checkout, outside the Nix store.
{
  config,
  lib,
  osConfig,
  pkgs,
  ...
}:
let
  models = builtins.fromJSON (builtins.readFile ../../../dotfiles/shared/models.json.tmpl);
  providers = lib.filterAttrs (
    id: _: builtins.match "sub2api-[a-z0-9-]+" id != null
  ) models.providers;
  runtime =
    if pkgs.stdenv.hostPlatform.isLinux then
      "/run/user/${toString osConfig.users.users.${config.home.username}.uid}/pi"
    else
      "${config.home.homeDirectory}/.local/state/pi";
in
{
  home.file = lib.mapAttrs' (
    id: _:
    lib.nameValuePair ".codex/${id}.config.toml" {
      source = config.lib.file.mkOutOfStoreSymlink "${runtime}/codex/${id}.config.toml";
    }
  ) providers;
}
