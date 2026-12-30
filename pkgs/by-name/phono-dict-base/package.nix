# Recommended base SQLite dictionary with pre-encoded term vectors for Phono 0.2.x; not in nixpkgs.
# Packaged from afirelily/Phono-P2C alongside phono-model so their encoding_id values stay aligned.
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
  pname = "phono-dict-base";
  version = "base-v3-3";

  src = fetchurl {
    url = "https://huggingface.co/afirelily/Phono-P2C/resolve/${rev}/dictionaries/phono-dict-${finalAttrs.version}.zip";
    hash = "sha256-71N5j5Z1Rwd4AKJkJzcxtkBr+2MvNRT3qWtAgxKRY40=";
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
    test -f "$out/dictionary.sqlite3"
    runHook postInstall
  '';

  passthru = {
    hfRepo = "afirelily/Phono-P2C";
    hfRev = rev;
    dictionaryId = "base-v3";
    dictionaryRevision = 3;
    encodingId = "803ecbf1aa07c104cf2adc66862b10932f7c75a784a42890e8d2a7215108cf95";
  };

  meta = {
    description = "Base SQLite dictionary with pre-encoded term vectors for Phono";
    homepage = "https://huggingface.co/afirelily/Phono-P2C";
    license = lib.licenses.gpl3Only;
    platforms = lib.platforms.all;
  };
})
