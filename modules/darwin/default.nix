# The nix-darwin modules that need no value of one machine. The Mac mini's default.nix imports this directory once;
# the modules that hold a machine's own values (its tunnel, its frp tunnels, its LAN address) stay in the host
# directory. Options that both platforms have are declared in modules/shared, which hosts import separately.
_: {
  imports = [
    ./tailnet-serve.nix
    ./docker.nix
    ./mihomo.nix
    ./concord.nix
    ./graalvm.nix
    # Renders the model API keys and the GitHub read token (modules/shared/sops-pi.nix) into pi's auth.json and
    # models.json at login.
    ./pi-render-secrets.nix
  ];
}
