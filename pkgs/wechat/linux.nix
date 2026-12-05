{
  pname,
  version,
  src,
  meta,
  appimageTools,
  kdePackages,
  libsForQt5,
  lib,
  nushell,
  writeTextFile,
}: let
  nuApplication = import ../../modules/home/shell/nu-application.nix {
    pkgs = {inherit lib writeTextFile;};
    inherit nushell;
  };
  appimageContents = appimageTools.extract {
    inherit pname version src;
    postExtract = ''
      patchelf --replace-needed libtiff.so.5 libtiff.so $out/opt/wechat/wechat
    '';
  };

  launcher = nuApplication {
    name = "wechat";
    file = ./launcher.nu;
    substitutions = {
      "@qtPlugins@" = "${libsForQt5.fcitx5-qt}/${libsForQt5.qtbase.qtPluginPrefix}:${kdePackages.fcitx5-qt}/${kdePackages.qtbase.qtPluginPrefix}";
    };
  };
in
  appimageTools.wrapAppImage {
    inherit pname version meta;

    src = appimageContents;

    extraInstallCommands = ''
      mkdir -p $out/share/applications
      cp ${appimageContents}/wechat.desktop $out/share/applications/

      mkdir -p $out/share/icons/hicolor/256x256/apps
      cp ${appimageContents}/wechat.png $out/share/icons/hicolor/256x256/apps/

      substituteInPlace $out/share/applications/wechat.desktop \
        --replace-fail AppRun wechat

      mv $out/bin/wechat $out/bin/.wechat-wrapped
      install -m755 ${launcher}/bin/wechat $out/bin/wechat

      substituteInPlace $out/bin/wechat \
        --replace-fail @wrapped@ $out/bin/.wechat-wrapped
    '';
  }
