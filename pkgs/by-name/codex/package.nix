# The locked nixpkgs pkgs/by-name/co/codex/package.nix builds an older CLI from source.
# Keep the complete upstream bundle (including the code-mode host and sandbox helpers)
# until nixpkgs catches up on both platforms.
{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  versionCheckHook,
  zstd,
}:
let
  inherit (stdenv.hostPlatform) system isLinux;
in
stdenv.mkDerivation (finalAttrs: {
  pname = "codex";
  version = "0.180.0";

  src = finalAttrs.passthru.sources.${system} or (throw "codex: unsupported system ${system}");
  passthru.sources = {
    x86_64-linux = fetchurl {
      url = "https://github.com/openai/codex/releases/download/rust-v${finalAttrs.version}/codex-package-x86_64-unknown-linux-musl.tar.zst";
      hash = "sha256-3Ml6vAo29XfJcF+ZBuP9+wQVYTidrPHh7Rjj8J8BKKE=";
    };
    aarch64-darwin = fetchurl {
      url = "https://github.com/openai/codex/releases/download/rust-v${finalAttrs.version}/codex-package-aarch64-apple-darwin.tar.zst";
      hash = "sha256-ca410sQTJ0URVapzSTv45INt0477f62KQpHu+ySY3Y0=";
    };
  };

  strictDeps = true;
  __structuredAttrs = true;
  nativeBuildInputs = [ zstd ] ++ lib.optionals isLinux [ autoPatchelfHook ];
  dontUnpack = true;
  dontConfigure = true;
  dontBuild = true;
  dontStrip = true;

  installPhase = ''
    runHook preInstall
    mkdir -p "$out"
    tar --zstd -xf "$src" -C "$out"
    runHook postInstall
  '';

  nativeInstallCheckInputs = [ versionCheckHook ];
  doInstallCheck = true;

  meta = {
    description = "OpenAI coding agent for the terminal";
    homepage = "https://developers.openai.com/codex/cli/";
    changelog = "https://github.com/openai/codex/releases/tag/rust-v${finalAttrs.version}";
    license = lib.licenses.asl20;
    mainProgram = "codex";
    platforms = builtins.attrNames finalAttrs.passthru.sources;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
})
