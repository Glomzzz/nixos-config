{ pkgs, ... }: {
  # The browser sandbox helper must be setuid root. A store file cannot carry that bit, so NixOS installs a
  # setuid copy at /run/wrappers/bin/wechat-sandbox, which the wechat package points CHROME_DEVEL_SANDBOX at.
  security.wrappers.wechat-sandbox = {
    source = pkgs.wechat.sandbox;
    owner = "root";
    group = "root";
    setuid = true;
  };
}
