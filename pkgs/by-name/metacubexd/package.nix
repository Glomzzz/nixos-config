# metacubexd, newer than nixpkgs: the Clash/mihomo web dashboard that concord-dashboard.service (Concord) and
# external-ui (mihomo) serve. Based on nixpkgs' pkgs/by-name/me/metacubexd/package.nix. The overlay in pkgs/default.nix
# makes this pkgs.metacubexd for every module that uses it. update-pkgs bumps version, src hash and pnpmDeps hash.
{
  lib,
  fetchFromGitHub,
  nix-update-script,
  nodejs,
  pnpm_10,
  fetchPnpmDeps,
  pnpmConfigHook,
  stdenv,
}:
stdenv.mkDerivation (finalAttrs: {
  pname = "metacubexd";
  version = "1.280.2";

  src = fetchFromGitHub {
    owner = "MetaCubeX";
    repo = "metacubexd";
    rev = "v${finalAttrs.version}";
    hash = "sha256-0hSA2ZuOwF5Z5cJRp177zFOB0MYMS9t2LnzbVweLDAU=";
  };

  nativeBuildInputs = [
    pnpmConfigHook
    pnpm_10
    nodejs
  ];

  pnpmDeps = fetchPnpmDeps {
    inherit (finalAttrs) pname version src;
    pnpm = pnpm_10;
    fetcherVersion = 3;
    hash = "sha256-7nv8ZMLs79B/PVFf6LqLKO4fmM8WALsaKyNB1iatVro=";
  };

  # 1.280 loads the Ubuntu font and Monaco's codicon font from fonts.google.com while it builds (the @nuxt/fonts
  # module), which the sandbox cannot reach: the build ends with getaddrinfo EAI_AGAIN. Dropping the module leaves
  # the dashboard on the browser's own sans-serif font; every other part of the page is unchanged.
  postPatch = ''
        substituteInPlace packages/ui/nuxt.config.ts \
          --replace-fail "    '@nuxt/fonts',
    " ""
  '';

  buildPhase = ''
    runHook preBuild

    export NUXT_TELEMETRY_DISABLED=1
    export NUXT_APP_BASE_URL='./'

    pnpm generate

    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall

    cp -r ./.output/public $out

    runHook postInstall
  '';

  passthru.updateScript = nix-update-script { };

  meta = {
    description = "Clash.Meta Dashboard, The Official One, XD";
    homepage = "https://github.com/MetaCubeX/metacubexd";
    license = lib.licenses.mit;
    platforms = lib.platforms.all;
    maintainers = with lib.maintainers; [ Guanran928 ];
  };
})
