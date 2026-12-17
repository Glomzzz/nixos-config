# plannotator: visual plan and code review for coding agents, installed as
# `plannotator`, plus the self-hosted paste service as `plannotator-paste` on Linux.
# Upstream builds the CLI with `bun build --compile`, and the installer and npm
# launcher download these same release binaries, so Nix pins the GitHub release
# assets instead of building the Bun workspace.
#
# One asset per platform in passthru.sources: x86_64-linux and aarch64-darwin for the
# Mac mini. update-pkgs bumps the version with nix-update, which rewrites the hash of
# the platform it runs on, then refreshes the other platforms' hashes through
# source-info.nix (scripts/update-pkgs/run.nu, other-systems). The darwin asset is an
# arm64 Mach-O that carries an ad-hoc code signature, which is what Apple Silicon
# requires, so it needs no patchelf and no re-signing.
{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  makeWrapper,
  versionCheckHook,
  git,
  gh,
  jujutsu,
  xdg-utils,
}: let
  inherit (stdenv.hostPlatform) system isLinux;
  version = "0.29.38";

  # In the outer scope, not an attribute of the derivation: mkDerivation exports every
  # attribute as an environment variable, which would pull the Linux paste binary into
  # the darwin build. Nothing on the Mac uses it.
  pasteSrc = fetchurl {
    url = "https://github.com/backnotprop/plannotator/releases/download/v${version}/plannotator-paste-linux-x64";
    hash = "sha256-oOyggHA5ccMPyFhrn96+Nx6uBv4FuICYmi2ZofIGiM4=";
  };
in
  stdenv.mkDerivation (finalAttrs: {
    pname = "plannotator";
    inherit version;

    src = finalAttrs.passthru.sources.${system} or (throw "plannotator: unsupported system ${system}");

    strictDeps = true;
    dontUnpack = true;

    nativeBuildInputs =
      lib.optionals isLinux [autoPatchelfHook]
      ++ [makeWrapper];

    dontConfigure = true;
    dontBuild = true;
    # Stripping can remove the payload that Bun appends to the executable.
    dontStrip = true;

    installPhase =
      ''
        runHook preInstall

        install -Dm755 "$src" "$out/bin/plannotator"
        wrapProgram "$out/bin/plannotator" \
          --suffix PATH : ${lib.makeBinPath (lib.optionals isLinux [xdg-utils] ++ [git gh jujutsu])}
      ''
      + lib.optionalString isLinux ''
        # Interpolated, not an attribute: pasteSrc lives in the outer scope, so it is not
        # exported into the builder environment.
        install -Dm755 ${pasteSrc} "$out/bin/plannotator-paste"
      ''
      + ''
        runHook postInstall
      '';

    nativeInstallCheckInputs = [versionCheckHook];
    doInstallCheck = true;

    passthru = {
      # Exposed for nix-update --custom-dep pasteSrc; passthru is not exported to the builder env.
      inherit pasteSrc;
      sources = {
        x86_64-linux = fetchurl {
          url = "https://github.com/backnotprop/plannotator/releases/download/v${finalAttrs.version}/plannotator-linux-x64";
          hash = "sha256-xpBjLH9cZ0ftacefmLkRzgDfIEtQAl5WwD21oim3jmQ=";
        };
        aarch64-darwin = fetchurl {
          url = "https://github.com/backnotprop/plannotator/releases/download/v${finalAttrs.version}/plannotator-darwin-arm64";
          hash = "sha256-qIWY8LxgTmuOTzV/1XHyqxm1U0f/L5948oV6Phcu6LQ=";
        };
      };
    };

    meta = {
      description = "Visual plan and code review for coding agents, with annotations and one-click feedback";
      homepage = "https://plannotator.ai";
      changelog = "https://github.com/backnotprop/plannotator/releases/tag/v${finalAttrs.version}";
      license = with lib.licenses; [
        mit
        asl20
      ];
      mainProgram = "plannotator";
      platforms = builtins.attrNames finalAttrs.passthru.sources;
      sourceProvenance = with lib.sourceTypes; [binaryNativeCode];
    };
  })
