{
  inputs,
  lib,
  ...
}:
let
  # Non-CN sources (cache.nixos.org, source tarballs, flake inputs) use the
  # mihomo mixed listener (modules/shared/mihomo/base.nix). Its rules still send CN destinations
  # direct. The USTC mirror and private ranges are excluded, so they never take
  # the proxy hop.
  proxyEnv = import ../../shared/nix-proxy-env.nix { inherit lib; };
in
{
  # The selector settings and caches are shared with nix-darwin; this file adds
  # the mihomo proxy, which only the NixOS hosts run.
  imports = [
    inputs.selector4nix.nixosModules.selector4nix
    ../../shared/selector4nix.nix
  ];

  systemd.services = {
    # selector4nix fetches upstream narinfo and NARs with reqwest, which reads
    # these variables.
    selector4nix.environment = proxyEnv;
    # Fixed-output source fetches run in the daemon, so it needs the same proxy.
    nix-daemon.environment = proxyEnv;
  };
}
