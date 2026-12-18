# Proxy environment for Nix downloads: mihomo's mixed listener on 127.0.0.1:20172, with the
# USTC mirror and private ranges direct so they never take the proxy hop. Used by the NixOS
# nix-daemon and selector4nix (modules/nixos/services/selector4nix.nix) and by the Mac's
# nix-daemon (hosts/darwin/macmini). Keep the list in sync with no_proxy_list in the Justfile.
{ lib }:
let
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
in
{
  http_proxy = proxy;
  https_proxy = proxy;
  no_proxy = noProxy;
  HTTP_PROXY = proxy;
  HTTPS_PROXY = proxy;
  NO_PROXY = noProxy;
}
