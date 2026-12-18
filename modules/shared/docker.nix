# Docker parts shared by NixOS and nix-darwin. The engine differs per platform: rootless Docker
# on NixOS (modules/nixos/services/docker.nix), a colima VM on macOS (modules/darwin/docker.nix).
{ username, ... }: {
  home-manager.users.${username}.programs.nushell.commandCompletions.docker.nuScripts = "use";
}
