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
    # This host decrypts with its own SSH host key, as the Mac mini does.
    ../../../shared/sops-host-key.nix
    # The model API keys and the GitHub read token, shared with the Mac mini.
    ../../../shared/sops-pi.nix
  ];

  sops = {
    defaultSopsFile = secretFiles.hosts.${hostname};
    defaultSopsFormat = "yaml";
  };
}
