# Cockpit Tools: account manager for AI IDEs, packaged from the upstream Linux AppImage.
# The AppImage bundles WebKitGTK and GTK, so the FHS wrapper needs no extra packages.
# Upstream declares no license, so the package is marked unfree.
{
  lib,
  stdenv,
  fetchurl,
  appimageTools,
  makeDesktopItem,
  symlinkJoin,
  coreutils,
  nushell,
}:
let
  mkNuDerivation = import ../../../lib/mk-nu-derivation.nix {
    inherit lib nushell;
    system = stdenv.hostPlatform.system;
  };
  pname = "cockpit-tools";
  version = "1.6.5";
  src = fetchurl {
    url = "https://github.com/jlcodes99/cockpit-tools/releases/download/v${version}/Cockpit.Tools_${version}_amd64.AppImage";
    hash = "sha256-QxZUNnqnNWXFlypi4jgDfr85qZjlOZ/2uMQJ4sHRzFA=";
  };

  appimageContents = appimageTools.extract {
    inherit pname version src;
  };

  app = appimageTools.wrapType2 {
    inherit pname version src;

    meta = {
      description = "Universal AI IDE account manager with multi-account switching and quota monitoring";
      homepage = "https://github.com/jlcodes99/cockpit-tools";
      license = lib.licenses.unfree;
      mainProgram = "cockpit-tools";
      platforms = [ "x86_64-linux" ];
      maintainers = [ ];
    };
  };

  desktopItem = makeDesktopItem {
    name = pname;
    desktopName = "Cockpit Tools";
    genericName = "AI IDE Account Manager";
    comment = "Universal AI IDE account manager";
    exec = "cockpit-tools %U";
    icon = pname;
    startupWMClass = pname;
    categories = [ "Development" ];
    mimeTypes = [
      "x-scheme-handler/cockpit-tools"
      "x-scheme-handler/cockpittools"
      "x-scheme-handler/zcode"
    ];
  };

  # The extracted AppImage already lays out its hicolor icons under usr/share/icons.
  icons = mkNuDerivation {
    name = "${pname}-${version}-icons";
    path = [ coreutils ];
    script = ''
      ^mkdir -p ($env.out | path join "share")
      ^cp -r ${appimageContents}/usr/share/icons ($env.out | path join "share")
    '';
  };
in
symlinkJoin {
  name = "${pname}-${version}";
  paths = [
    app
    desktopItem
    icons
  ];
  inherit (app) meta;
  # nix-update (scripts/update-pkgs) reads the version and the download from here; passthru does not change the derivation.
  passthru = { inherit pname version src; };
}
