# Beta01 RVQ96 neural Pinyin-to-Chinese model for Phono 0.2.x; not in nixpkgs.
# Packaged from afirelily/Phono-P2C so NixOS hosts receive a version-matched
# model alongside phono-core and phono-fcitx5-addon.
{
  lib,
  stdenvNoCC,
  fetchurl,
  python3,
}:
let
  rev = "eb4e0a4a37c0b4a73b51e321c851ced7d48d9fe2";
in
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "phono-model";
  version = "beta01-rvq96-3";

  src = fetchurl {
    url = "https://huggingface.co/afirelily/Phono-P2C/resolve/${rev}/models/phono-model-${finalAttrs.version}.zip";
    hash = "sha256-ES9jj/EsZ7o0UkfHdirFPqJVHHpaLw9GlMSjmgMouqY=";
  };

  strictDeps = true;
  __structuredAttrs = true;
  # The upstream archive uses ZIP Zstandard (method 93), which Python 3.14's zipfile supports natively.
  nativeBuildInputs = [ python3 ];

  dontUnpack = true;
  dontConfigure = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall
    mkdir -p "$out"
    python3 -m zipfile -e "$src" "$out"
    test -f "$out/manifest.json"
    runHook postInstall
  '';

  passthru = {
    hfRepo = "afirelily/Phono-P2C";
    hfRev = rev;
    modelId = "beta01-rvq96";
    modelRevision = 3;
    encodingId = "803ecbf1aa07c104cf2adc66862b10932f7c75a784a42890e8d2a7215108cf95";
  };

  meta = {
    description = "Neural Pinyin-to-Chinese Beta01 RVQ96 model package for Phono";
    homepage = "https://huggingface.co/afirelily/Phono-P2C";
    license = lib.licenses.cc-by-nc-40;
    platforms = lib.platforms.all;
  };
})
