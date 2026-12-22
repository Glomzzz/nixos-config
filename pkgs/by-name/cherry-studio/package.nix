{
  lib,
  fetchurl,
  appimageTools,
  symlinkJoin,
  coreutils,
  nushell,
  stdenv,
}:
let
  mkNuDerivation = import ../../../lib/mk-nu-derivation.nix {
    inherit lib nushell;
    system = stdenv.hostPlatform.system;
  };
  pname = "cherry-studio";
  version = "2.2.10";
  src = fetchurl {
    url = "https://github.com/CherryHQ/cherry-studio/releases/download/v${version}/Cherry-Studio-${version}-linux-x64.AppImage";
    hash = "sha256-A3EYS15WwjMu5925DHKimU97mF54i3al/1dI0NrxMvs=";
  };

  appimageContents = appimageTools.extract {
    inherit pname version src;
  };

  app = appimageTools.wrapType2 {
    inherit pname version src;

    extraPkgs =
      pkgs: with pkgs; [
        libsecret
        libnotify
      ];

    meta = {
      description = "Desktop client for LLMs and AI tools";
      homepage = "https://github.com/CherryHQ/cherry-studio";
      license = lib.licenses.gpl3Plus;
      mainProgram = "cherry-studio";
      platforms = [ "x86_64-linux" ];
      maintainers = [ ];
    };
  };

  icon = mkNuDerivation {
    name = "${pname}-${version}-icon";
    path = [ coreutils ];
    script = ''
      ^install -Dm444 "${appimageContents}/CherryStudio.png" ($env.out | path join "share" "icons" "hicolor" "512x512" "apps" "cherry-studio.png")
    '';
  };
in
symlinkJoin {
  name = "${pname}-${version}";
  paths = [
    app
    icon
  ];
  inherit (app) meta;
  # nix-update (scripts/update-pkgs) reads the version and the download from here; passthru does not change the derivation.
  passthru = { inherit pname version src; };
}
