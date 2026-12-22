{
  lib,
  rustPlatform,
  fetchFromGitHub,
  installShellFiles,
  nix-update-script,
}:
rustPlatform.buildRustPackage (finalAttrs: {
  pname = "mandible";
  version = "0.9.2";

  src = fetchFromGitHub {
    owner = "AS-FOSS";
    repo = "mandible";
    tag = "v${finalAttrs.version}";
    hash = "sha256-NdtwMnO750/ZlfoqRx5gEFcBIJVgE8WSo56zCX8IF2E=";
  };

  cargoHash = "sha256-gtBW7y9jaf5v7u7lWib5A2uYZwKirQLYUr1Yur6EqrY=";

  nativeBuildInputs = [ installShellFiles ];

  doCheck = false;

  cargoBuildFlags = [
    "--package"
    "mandible"
  ];

  postInstall = ''
    installManPage packaging/mandible.1

    mandibleBin="$(find target -type f -path '*/release/mandible' -print -quit)"
    test -n "$mandibleBin"
    completionDir="$TMPDIR/mandible-completions"
    mkdir -p "$completionDir"
    "$mandibleBin" --completions bash > "$completionDir/mandible.bash"
    "$mandibleBin" --completions zsh > "$completionDir/_mandible"
    installShellCompletion --cmd mandible \
      --bash "$completionDir/mandible.bash" \
      --zsh "$completionDir/_mandible"
  '';

  passthru.updateScript = nix-update-script { };

  meta = {
    description = "TUI manual viewer for command-line tools";
    homepage = "https://github.com/AS-FOSS/mandible";
    changelog = "https://github.com/AS-FOSS/mandible/blob/v${finalAttrs.version}/CHANGELOG.md";
    license = with lib.licenses; [
      asl20
      mit
    ];
    mainProgram = "mandible";
    platforms = lib.platforms.unix;
  };
})
