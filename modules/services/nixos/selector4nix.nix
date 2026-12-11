{
  inputs,
  lib,
  ...
}: let
  # Non-CN sources (cache.nixos.org, source tarballs, flake inputs) use the
  # mihomo mixed listener (mihomo/base.nix). Its rules still send CN destinations
  # direct. The USTC mirror and private ranges are excluded here, so they never
  # take the proxy hop.
  proxy = "http://127.0.0.1:20172";
  noProxy = lib.concatStringsSep "," [
    "localhost"
    "127.0.0.1"
    "::1"
    "10.0.0.0/8"
    "172.16.0.0/12"
    "192.168.0.0/16"
    "100.64.0.0/10"
    "mirrors.ustc.edu.cn"
  ];
  proxyEnv = {
    http_proxy = proxy;
    https_proxy = proxy;
    no_proxy = noProxy;
    HTTP_PROXY = proxy;
    HTTPS_PROXY = proxy;
    NO_PROXY = noProxy;
  };
in {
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
