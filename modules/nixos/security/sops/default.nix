{
  hostname,
  inputs,
  secretFiles,
  ...
}: {
  imports = [
    inputs.sops-nix.nixosModules.sops
    ./tailscale.nix
    ./yubikey-pin.nix
    # The model API keys and the GitHub read token, shared with the Mac mini.
    ../../../shared/sops-pi.nix
  ];

  sops = {
    defaultSopsFile = secretFiles.hosts.${hostname};
    defaultSopsFormat = "yaml";
    age.sshKeyPaths = ["/etc/ssh/ssh_host_ed25519_key"];
  };
}
