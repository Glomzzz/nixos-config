# Bun release binaries: the x86_64-linux baseline build (for CPUs without AVX2) and the
# aarch64-darwin build for the Mac mini. update-pkgs bumps the version with nix-update, which
# rewrites the hash of the platform it runs on, then refreshes the other platforms' hashes
# (scripts/update-pkgs/run.nu, other-systems).
{
  lib,
  stdenvNoCC,
  fetchurl,
  autoPatchelfHook,
  unzip,
  openssl,
  installShellFiles,
  cctools,
  darwin,
  rcodesign,
}: let
  inherit (stdenvNoCC.hostPlatform) system isDarwin isLinux;
in
  stdenvNoCC.mkDerivation (finalAttrs: {
    pname = "bun";
    version = "1.4.5";

    src = finalAttrs.passthru.sources.${system} or (throw "bun: unsupported system ${system}");

    strictDeps = true;
    nativeBuildInputs =
      lib.optionals isLinux [autoPatchelfHook]
      ++ [
        installShellFiles
        unzip
      ];
    buildInputs = [openssl];

    dontConfigure = true;
    dontBuild = true;

    installPhase = ''
      runHook preInstall
      install -Dm755 ./bun $out/bin/bun
      ln -s $out/bin/bun $out/bin/bunx
      runHook postInstall
    '';

    postPhases = ["postPatchelf"];
    # On macOS, point the system ICU reference at nixpkgs' ICU and re-sign the edited binary,
    # as nixpkgs' bun does.
    postPatchelf =
      lib.optionalString isDarwin ''
        '${lib.getExe' cctools "${cctools.targetPrefix}install_name_tool"}' $out/bin/bun \
          -change /usr/lib/libicucore.A.dylib '${lib.getLib darwin.ICU}/lib/libicucore.A.dylib'
        '${lib.getExe rcodesign}' sign --code-signature-flags linker-signed $out/bin/bun
      ''
      + ''
        installShellCompletion --cmd bun \
          --bash <(SHELL="bash" $out/bin/bun completions) \
          --zsh <(SHELL="zsh" $out/bin/bun completions)
      '';

    passthru.sources = {
      x86_64-linux = fetchurl {
        url = "https://github.com/oven-sh/bun/releases/download/bun-v${finalAttrs.version}/bun-linux-x64-baseline.zip";
        hash = "sha256-3LI6GKHC//EtV7zvaW27tC62f94p9DgW7LWVRZokxGM=";
      };
      aarch64-darwin = fetchurl {
        url = "https://github.com/oven-sh/bun/releases/download/bun-v${finalAttrs.version}/bun-darwin-aarch64.zip";
        hash = "sha256-tda8LhPK8U5XyJZh6J79Bz/xYWW0G/5DiCYWQQYJzRA=";
      };
    };

    meta = {
      description = "Incredibly fast JavaScript runtime, bundler, transpiler and package manager";
      homepage = "https://bun.sh";
      changelog = "https://bun.sh/blog/bun-v${finalAttrs.version}";
      license = with lib.licenses; [
        mit
        lgpl21Only
      ];
      mainProgram = "bun";
      platforms = builtins.attrNames finalAttrs.passthru.sources;
      sourceProvenance = with lib.sourceTypes; [binaryNativeCode];
    };
  })
