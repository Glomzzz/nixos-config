# Plain `codex` (no -p) uses one Sub2API group, through Codex's system configuration layer.
# ~/.codex/config.toml stays a writable user file and overrides it, as do the -p profiles.
# The link targets the profile pi-render-secrets writes (modules/shared/pi-render-secrets.nu).
{
  config,
  pkgs,
  username,
  ...
}:
let
  user = config.users.users.${username};
  runtime =
    if pkgs.stdenv.hostPlatform.isLinux then
      "/run/user/${toString user.uid}/pi"
    else
      "${user.home}/.local/state/pi";
in
{
  environment.etc."codex/config.toml".source = "${runtime}/codex/sub2api-openai.config.toml";
}
