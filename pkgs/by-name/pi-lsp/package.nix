# pi-lsp: LSP tools for the pi coding agent, loaded by pi as a local package
# (~/.local/share/pi/packages/pi-lsp, modules/home/programs/dev/pi.nix).
# Upstream lists the pi host packages (@earendil-works/pi-ai, pi-coding-agent, typebox)
# under dependencies, so pi's git install puts private copies in node_modules and warns.
# The extension imports nothing else at runtime, so the package ships without
# node_modules and declares the host packages as "*" peers only.
{
  lib,
  stdenvNoCC,
  fetchFromGitHub,
  jq,
  nix-update-script,
}:
stdenvNoCC.mkDerivation {
  pname = "pi-lsp";
  version = "0.1.0-unstable-2026-08-11";

  src = fetchFromGitHub {
    owner = "gitawego";
    repo = "pi-lsp";
    rev = "9dbd89a8b1c53b3663049b6d08426dd63748f306";
    hash = "sha256-9pkYjk5ZH01WCsiNIYXBmTL0W7/ULtZ+OeGgsjQuvWI=";
  };

  strictDeps = true;
  nativeBuildInputs = [ jq ];

  dontConfigure = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall

    mkdir -p "$out"
    cp -r extensions src README.md LICENSE "$out"/
    find "$out/src" -name '*.spec.ts' -delete
    jq '
      del(.dependencies, .devDependencies, .scripts)
      | .peerDependencies = {
          "@earendil-works/pi-ai": "*",
          "@earendil-works/pi-coding-agent": "*",
          "typebox": "*"
        }
    ' package.json > "$out/package.json"

    runHook postInstall
  '';

  passthru.updateScript = nix-update-script { extraArgs = [ "--version=branch" ]; };

  meta = {
    description = "Config-driven Language Server Protocol integration for the pi coding agent";
    homepage = "https://github.com/gitawego/pi-lsp";
    license = lib.licenses.mit;
    platforms = lib.platforms.all;
  };
}
