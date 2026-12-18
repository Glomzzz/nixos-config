# Every secret on a host decrypts with that host's own SSH host key, so no host needs the YubiKey at boot or
# at activation. The host that imports this module must also import the sops-nix module for its platform.
_: {
  sops.age.sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];
}
