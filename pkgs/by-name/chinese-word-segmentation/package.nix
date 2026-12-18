{
  lib,
  stdenv,
  fetchFromGitHub,
  makeWrapper,
  nix-update-script,
}:
stdenv.mkDerivation (
  {
    pname = "chinese-word-segmentation";
    version = "0-unstable-2025-09-03";

    # Upstream has no tags; the pin is the master commit reviewed for this package.
    # Submodules provide the vendored cppjieba and limonp sources cnws compiles against.
    src = fetchFromGitHub {
      owner = "kanglmf";
      repo = "emacs-chinese-word-segmentation";
      rev = "fd2e711dc7fd957267df5056a57575b3eb090ac4";
      fetchSubmodules = true;
      hash = "sha256-TnlrAA3KuQsBvmcc7yk0IKLpaSyJg8e1wGKBbF5b9pI=";
    };

    nativeBuildInputs = [ makeWrapper ];
    postPatch = ''
      cp ${./cnws-offsets.hpp} cnws-offsets.hpp
      substituteInPlace cnws.cpp \
        --replace-fail 'using namespace std;' '#include "cnws-offsets.hpp"
      using namespace std;' \
        --replace-fail '  vector<string> words;' '  if (argc == 7 && string(argv[6]) == "--offsets-v1") return offsets_v1::run(jieba);
        vector<string> words;'
    '';

    # The Makefile's default target builds only the stdin/stdout `cnws` helper.
    # The Emacs side (cns.el) is loaded from its Git source by ~/.config/emacs.
    installPhase = ''
      runHook preInstall

      install -Dm755 cnws "$out/bin/cnws"
      mkdir -p "$out/share/chinese-word-segmentation"
      cp -r cppjieba/dict "$out/share/chinese-word-segmentation/dict"

      dict="$out/share/chinese-word-segmentation/dict"
      makeWrapper "$out/bin/cnws" "$out/bin/cnws-offsets" \
        --add-flag "$dict/jieba.dict.utf8" --add-flag "$dict/hmm_model.utf8" \
        --add-flag "$dict/user.dict.utf8" --add-flag "$dict/idf.utf8" \
        --add-flag "$dict/stop_words.utf8" --add-flag --offsets-v1

      runHook postInstall
    '';

    passthru.updateScript = nix-update-script { };

    meta = {
      description = "Jieba-based Chinese word segmentation helper for Emacs word motion";
      homepage = "https://github.com/kanglmf/emacs-chinese-word-segmentation";
      license = lib.licenses.gpl3Plus;
      mainProgram = "cnws";
      platforms = lib.platforms.unix;
    };
  }
  # cppjieba's bundled limonp calls std::ptr_fun and std::bind2nd. libc++ (clang on macOS) drops them
  # in C++17, clang's default; this macro restores them. GCC's libstdc++ still ships them, so Linux
  # builds are unchanged. Checked with libcxxStdenv on Linux: same offsets as the GCC build.
  // lib.optionalAttrs (stdenv.cc.libcxx != null) {
    env.NIX_CFLAGS_COMPILE = "-D_LIBCPP_ENABLE_CXX17_REMOVED_BINDERS";
  }
)
