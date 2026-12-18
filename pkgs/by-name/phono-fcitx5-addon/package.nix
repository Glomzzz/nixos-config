{
  lib,
  stdenv,
  fetchFromGitHub,
  cmake,
  boost,
  gettext,
  pkg-config,
  fcitx5,
  libime,
  nlohmann_json,
  phono-core,
  nix-update-script,
}:
stdenv.mkDerivation rec {
  pname = "phono-fcitx5-addon";
  version = "0.1.4";

  src = fetchFromGitHub {
    owner = "phono-project";
    repo = "phono-fcitx5-addon";
    tag = "v${version}";
    hash = "sha256-wQkm51lONMsXgWuG53fVPBvEl0Z5t9KDtoanr4JHNdE=";
  };

  nativeBuildInputs = [
    cmake
    gettext
    pkg-config
  ];

  passthru.updateScript = nix-update-script { };
  buildInputs = [
    boost
    fcitx5
    libime
    nlohmann_json
    phono-core
  ];

  cmakeFlags = [
    (lib.cmakeBool "BUILD_TESTING" false)
    (lib.cmakeBool "PHONO_BUNDLE_CORE" false)
    (lib.cmakeFeature "PHONO_SDK_PREFIX" "${phono-core}")
    (lib.cmakeFeature "PHONO_PINYIN_DICT" "${libime}/share/libime/sc.dict")
    (lib.cmakeFeature "PHONO_FCITX_ADDON_DIR" "lib/fcitx5")
    (lib.cmakeFeature "PHONO_FCITX_DATA_DIR" "share/fcitx5")
  ];

  meta = {
    description = "Local neural Pinyin and Shuangpin input methods for Fcitx5";
    homepage = "https://github.com/phono-project/phono-fcitx5-addon";
    license = lib.licenses.apache20;
    platforms = [ "x86_64-linux" ];
  };
}
