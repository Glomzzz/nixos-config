# Docker parts shared by NixOS and nix-darwin. The engine differs per platform: rootless Docker
# on NixOS (modules/services/nixos/docker.nix), a colima VM on macOS (hosts/darwin/macmini/docker.nix).
{username, ...}: {
  home-manager.users.${username}.programs.nushell.commandCompletions.docker.nuScripts = "use";
}
