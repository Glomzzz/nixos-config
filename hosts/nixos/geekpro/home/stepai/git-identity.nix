# StepAI commit identity for git and jj on the GeekPro desktop only. The shared git.nix
# defaults to the personal identity with lib.mkDefault, so this wins.
{
  lib,
  osConfig,
  ...
}:
{
  # Git reads the StepAI identity through an include rendered by sops-nix.
  programs.git.includes = [
    { path = osConfig.sops.templates."stepai-git-identity".path; }
  ];

  # jj has no include support; the rendered identity is copied into conf.d, which jj reads with
  # higher precedence than config.toml.
  home.activation.stepaiJjIdentity = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    src=${lib.escapeShellArg osConfig.sops.templates."stepai-jj-identity".path}
    dst="$HOME/.config/jj/conf.d/stepai.toml"
    if [ -r "$src" ]; then
      run mkdir -p $VERBOSE_ARG "$(dirname "$dst")"
      run install -m 600 $VERBOSE_ARG "$src" "$dst"
    fi
  '';
}
