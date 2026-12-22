# The Mac mini is reached with this host's own software key: ~/.ssh/id_ed25519, the key that
# users/glom/ssh/authorized-keys.nix authorizes on every NixOS host and that the Mac's
# authorized_keys now accepts from the tailnet. The shared modules/home/shell/ssh.nix entry
# names ~/.ssh/id_ed25519_macmini, which exists only on the laptop, so ssh found no file
# identity here and fell back to the YubiKey: every connection needed the card. identityAgent
# "none" and the ssh-proxy-mac-mini ProxyCommand stay as the shared entry sets them.
# StepAI SSH hosts come from the sops template in hosts/nixos/geekpro/nixos/stepai/sops.nix; only
# the stepai alias forwards the agent.
{ lib, osConfig, ... }:
let
  zephyrus = {
    hostname = "zephyrus";
    identityAgent = "none";
    identityFile = [ "~/.ssh/id_ed25519" ];
  };
in
{
  programs.ssh = {
    includes = [ osConfig.sops.templates."stepai-ssh".path ];
    settings = {
      "macmini mac-mini".identityFile = lib.mkForce [ "~/.ssh/id_ed25519" ];
      inherit zephyrus;
      # Only this interactive alias lends the card to the laptop. Use a
      # dedicated socket so ordinary SSH and desktop sessions stay local.
      zephyrus-yubikey = zephyrus // {
        remoteForward = "/run/user/1000/gnupg/S.gpg-agent.geekpro /run/user/1000/gnupg/S.gpg-agent.extra";
        exitOnForwardFailure = true;
        requestTTY = "yes";
        remoteCommand = "exec nu --login --execute use-geekpro-yubikey";
      };
      zephyrus = {
        identityAgent = "none";
        identityFile = [ "~/.ssh/id_ed25519" ];
      };
      stepai = {
        ForwardAgent = true;
      };
    };
  };
}
