# Docker on macOS runs in a Linux VM. colima starts its default profile as a launchd agent at
# login (like rootless Docker, which stays up on NixOS) and makes itself the active docker
# context. The VM uses colima's defaults (2 CPUs, 2 GiB memory).
{
  pkgs,
  username,
  ...
}: {
  imports = [../../../modules/shared/docker.nix];

  home-manager.users.${username} = {
    services.colima.enable = true;
    home.packages = [pkgs.docker-client];
    # `docker buildx` finds its plugin in ~/.docker/cli-plugins. Homebrew's docker-buildx formula
    # goes in the Homebrew step; this is the Nix replacement.
    home.file.".docker/cli-plugins/docker-buildx".source = "${pkgs.docker-buildx}/bin/docker-buildx";
  };
}
