# Phono Fcitx5 neural Pinyin and Shuangpin input method addon; not in nixpkgs.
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
  python3,
  qt6Packages,
  nix-update-script,
}:
stdenv.mkDerivation (finalAttrs: {
  pname = "phono-fcitx5-addon";
  version = "0.2.0";

  src = fetchFromGitHub {
    owner = "phono-project";
    repo = "phono-fcitx5-addon";
    tag = "v${finalAttrs.version}";
    hash = "sha256-JngeSP66L7Fx9hPXlYdHrINJZnAT7Vec3nj/S+9Ldkc=";
  };

  patches = [ ./keep-loaded-engine-on-cancel.patch ];

  strictDeps = true;
  __structuredAttrs = true;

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

  nativeCheckInputs = [ python3 ];
  checkInputs = [ qt6Packages.fcitx5-chinese-addons ];
  doCheck = true;

  cmakeFlags = [
    (lib.cmakeBool "BUILD_TESTING" finalAttrs.finalPackage.doCheck)
    (lib.cmakeBool "PHONO_BUNDLE_CORE" false)
    (lib.cmakeFeature "PHONO_SDK_PREFIX" "${phono-core}")
    (lib.cmakeFeature "PHONO_PINYIN_DICT" "${libime}/share/libime/sc.dict")
    (lib.cmakeFeature "PHONO_FCITX_ADDON_DIR" "lib/fcitx5")
    (lib.cmakeFeature "PHONO_FCITX_DATA_DIR" "share/fcitx5")
    (lib.cmakeFeature "PHONO_NATIVE_DATA_DIR" "${qt6Packages.fcitx5-chinese-addons}/share/fcitx5")
    (lib.cmakeFeature "PHONO_NATIVE_ADDON_DIR" "${qt6Packages.fcitx5-chinese-addons}/lib/fcitx5")
  ];

  meta = {
    description = "Local neural Pinyin and Shuangpin input methods for Fcitx5";
    homepage = "https://github.com/phono-project/phono-fcitx5-addon";
    changelog = "https://github.com/phono-project/phono-fcitx5-addon/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.apache20;
    platforms = [ "x86_64-linux" ];
  };
})
