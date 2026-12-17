{
  pname,
  version,
  src,
  meta,
  appimageTools,
  buildFHSEnv,
  gnutar,
  kdePackages,
  libsForQt5,
  lib,
  nushell,
  runCommand,
  writeShellScript,
  writeTextFile,
}: let
  nuApplication = import ../../../modules/home/shell/nu-application.nix {
    pkgs = {inherit lib writeTextFile;};
    inherit nushell;
  };

  appimageContents = appimageTools.extract {inherit pname version src;};

  # AppRun installs this payload under /opt with pkexec and AppArmor, which this NixOS host does not use.
  # The payload runs in place from the store instead.
  payload = runCommand "${pname}-payload-${version}" {nativeBuildInputs = [gnutar];} ''
    mkdir -p $out
    tar -xf ${appimageContents}/wechat-payload.tar -C $out
  '';

  # Chromium's SUID sandbox helper must be setuid root, which a store file cannot be. The NixOS module installs a
  # setuid copy here (security.wrappers.wechat-sandbox), and CHROME_DEVEL_SANDBOX points the browser at it.
  sandboxPath = "/run/wrappers/bin/wechat-sandbox";

  wechatFhs = buildFHSEnv (appimageTools.defaultFhsEnvArgs
    // {
      name = pname;
      runScript = writeShellScript "wechat-run" ''
        export APPDIR=${payload}
        export PATH=${payload}:$PATH
        export CHROME_DEVEL_SANDBOX=${sandboxPath}
        exec ${payload}/wechat "$@"
      '';
    });

  launcher = nuApplication {
    name = "wechat";
    file = ./launcher.nu;
    substitutions = {
      "@qtPlugins@" = "${libsForQt5.fcitx5-qt}/${libsForQt5.qtbase.qtPluginPrefix}:${kdePackages.fcitx5-qt}/${kdePackages.qtbase.qtPluginPrefix}";
    };
  };
in
  runCommand "${pname}-${version}" {
    inherit pname version meta;
    passthru.sandbox = "${payload}/RadiumWMPF/runtime/WeChatAppEx_sandbox";
  } ''
    mkdir -p $out/bin $out/share/applications $out/share/icons/hicolor/256x256/apps

    ln -s ${wechatFhs}/bin/${pname} $out/bin/.wechat-wrapped
    install -m755 ${launcher}/bin/wechat $out/bin/wechat
    substituteInPlace $out/bin/wechat \
      --replace-fail @wrapped@ $out/bin/.wechat-wrapped

    cp ${appimageContents}/wechat.desktop $out/share/applications/
    substituteInPlace $out/share/applications/wechat.desktop \
      --replace-fail AppRun wechat

    cp ${appimageContents}/wechat.png $out/share/icons/hicolor/256x256/apps/
  ''
