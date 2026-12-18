# frpc's configuration as data, rendered to JSON by frpc.nix. frp reads JSON with the same field
# names as TOML, so builtins.toJSON needs no escaping here. This mirrors the hand-written
# /Users/glom/frp/frpc.toml it replaces; the Chinese comments in that file were notes about
# loginFailExit and poolCount.
#
# The token is deliberately absent: frp renders the config file as a Go template before parsing it,
# so "{{ .Envs.<tokenEnv> }}" becomes the environment variable frpc-start exports from the sops
# secret, and no credential is ever written to the Nix store.
{ tokenEnv }: {
  serverAddr = "hk.server.glomzzz.com";
  serverPort = 37219;

  auth = {
    method = "token";
    token = "{{ .Envs.${tokenEnv} }}";
  };

  transport = {
    tls.enable = true;
    poolCount = 5;
  };

  # Keep retrying when the first connection fails, so a late network at boot does not stop frpc.
  loginFailExit = false;

  log = {
    to = "/Users/glom/Library/Logs/frpc.log";
    level = "info";
    maxDays = 3;
  };

  proxies = [
    {
      name = "mc-java";
      type = "tcp";
      localIP = "127.0.0.1";
      localPort = 9007;
      remotePort = 9007;
    }
    {
      name = "mc-poke";
      type = "tcp";
      localIP = "127.0.0.1";
      localPort = 9008;
      remotePort = 9008;
    }
  ];
}
