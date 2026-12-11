{
  secretFiles,
  username,
  ...
}: {
  # Shared with the other hosts (shared/nodes.yaml); this host's key decrypts it at activation.
  sops.secrets."tailscale/ip" = {
    sopsFile = secretFiles.shared.nodes;
    owner = username;
  };
}
