{
  lib,
  rustPlatform,
  fetchFromGitHub,
  makeWrapper,
  pkg-config,
  sqlite,
  gitMinimal,
  curl,
  jq,
  bash,
  coreutils,
  writableTmpDirAsHomeHook,
  versionCheckHook,
  nix-update-script,
}:

rustPlatform.buildRustPackage (finalAttrs: {
  pname = "rtk";
  version = "1.3.0";
  __structuredAttrs = true;

  src = fetchFromGitHub {
    owner = "rtk-ai";
    repo = "rtk";
    tag = "v${finalAttrs.version}";
    hash = "sha256-xLHs8+kw9hSGbenKBryCSpkLsYB5LseqBpLV/XCyAd0=";
  };

  cargoHash = "sha256-rom7Axo1S0J8mqddO3K5qZdzlyBFKTVmkzXeZzLA1qU=";

  postPatch = ''
    # The exec-equivalence oracle writes stub commands with a /usr/bin/env shebang, which does
    # not exist in the Nix sandbox; the stubs then never run and every trace comes back empty.
    substituteInPlace tests/exec_equivalence_test.rs \
      --replace-fail '#!/usr/bin/env bash' '#!${lib.getExe bash}'
    substituteInPlace tests/run_shell_test.rs \
      --replace-fail /usr/bin/printf ${lib.getExe' coreutils "printf"} \
      --replace-fail /bin/echo ${lib.getExe' coreutils "echo"} \
      --replace-fail /bin/true ${lib.getExe' coreutils "true"} \
      --replace-fail /bin/false ${lib.getExe' coreutils "false"}
  '';

  nativeBuildInputs = [
    makeWrapper
    pkg-config
  ];

  buildInputs = [
    sqlite
  ];

  env.LIBSQLITE3_SYS_USE_PKG_CONFIG = "1";

  postInstall = ''
    wrapProgram $out/bin/rtk \
      --prefix PATH : ${lib.makeBinPath [ gitMinimal ]}
  '';

  nativeCheckInputs = [
    curl
    gitMinimal
    jq
    writableTmpDirAsHomeHook
  ];

  checkFlags = [
    # Waits on a shim subprocess that never gets scheduled inside the build sandbox, so it only ever
    # fails on its own 60s timeout.
    "--skip=signalled_run_still_prints_captured_output"
  ];

  __darwinAllowLocalNetworking = true;

  nativeInstallCheckInputs = [
    versionCheckHook
  ];
  doInstallCheck = true;

  passthru.updateScript = nix-update-script {
    extraArgs = [
      "--version-regex"
      "^v([0-9.]+)$"
    ];
  };

  meta = {
    description = "CLI proxy that reduces LLM token consumption by 60-90% on common dev commands";
    homepage = "https://github.com/rtk-ai/rtk";
    changelog = "https://github.com/rtk-ai/rtk/blob/${finalAttrs.src.tag}/CHANGELOG.md";
    license = lib.licenses.asl20;
    mainProgram = "rtk";
    platforms = lib.platforms.linux ++ lib.platforms.darwin;
  };
})
