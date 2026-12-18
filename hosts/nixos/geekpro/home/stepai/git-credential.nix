# StepAI Git credential helper. Git asks for the PAT per operation. The helper answers only for
# the host in stepai.git_host (a sops-nix runtime file, never a build-time literal), and decrypts
# stepai_jihu through SOPS on each request (YubiKey PIN and touch). Nothing is written to Git
# config or disk. The Python script stays next to this module.
{
  lib,
  osConfig,
  pkgs,
  secretFiles,
  username,
  ...
}:
let
  helper = pkgs.writeShellApplication {
    name = "stepai-git-credential";
    runtimeInputs = [ pkgs.gnupg ];
    text = ''
      exec ${pkgs.python3}/bin/python3 ${./git-credential.py} \
        --sops-program ${pkgs.sops}/bin/sops \
        --secrets-file ${secretFiles.users.${username}} \
        --host-file ${lib.escapeShellArg osConfig.sops.secrets."stepai/git_host".path} "$@"
    '';
  };
in
{
  programs.git.settings.credential.helper = "!${helper}/bin/stepai-git-credential";
}
