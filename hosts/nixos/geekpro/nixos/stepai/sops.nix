# StepAI secrets and the sops-nix templates rendered from them (docs/stepai.md). Values live in
# secrets/hosts/geekpro.yaml under stepai.* (nixos-secrets); this host's shared sops module sets
# that file as the default. Nix evaluation cannot read them, so sops-nix exposes them at
# activation: plain secret files for the credential helper, and rendered templates for the SSH
# and Git/JJ configuration that needs them inline.
{
  config,
  username,
  ...
}:
let
  secret = {
    owner = username;
    mode = "0400";
  };
  placeholder = name: config.sops.placeholder.${name};
  server = placeholder "stepai/server_ip";
  gitHost = placeholder "stepai/git_host";
in
{
  sops = {
    secrets = {
      "stepai/email" = secret;
      "stepai/git_host" = secret;
      "stepai/server_ip" = secret;
    };

    templates = {
      # Included by ~/.ssh/config in hosts/nixos/geekpro/home/shell/ssh.nix. StepAI hosts use
      # software keys, not the YubiKey.
      "stepai-ssh" = {
        owner = username;
        mode = "0400";
        content = ''
          Host ${server}
            IdentityFile ~/.ssh/id_ed25519
            IdentityAgent none

          Host ${gitHost}
            IdentityFile ~/.ssh/jihulab
            IdentityAgent none

          Host * !${server} !${gitHost}
            IdentityFile ~/.ssh/yubikey-openpgp.pub
        '';
      };

      # GeekPro only: Git identity for StepAI repositories.
      "stepai-git-identity" = {
        owner = username;
        mode = "0400";
        content = ''
          [user]
            email = ${placeholder "stepai/email"}
        '';
      };

      # GeekPro only: jj reads conf.d/*.toml, copied there at activation.
      "stepai-jj-identity" = {
        owner = username;
        mode = "0400";
        content = ''
          [user]
          email = "${placeholder "stepai/email"}"
        '';
      };
    };
  };
}
