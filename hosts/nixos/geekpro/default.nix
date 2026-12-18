# The GeekPro-17IRR desktop (nixosConfigurations.geekpro, hostname "geekpro"): the shared NixOS
# host settings, this desktop's hardware, and the modules only this machine uses. The StepAI
# workstation configuration also lives here; its packages come from the private shell-tools-nix
# flake input (see docs/stepai.md).
{ inputs, username, ... }: {
  imports = [
    ../shared.nix
    ../../../hardware/geekpro-17irr
    ./nixos/core/networking.nix
    ./nixos/programs/aiknowledge.nix
    ./nixos/programs/android.nix
    ./nixos/programs/python.nix
    ./nixos/services/cloudflared.nix
    ./nixos/services/openssh.nix
    ./nixos/services/plannotator-inbox.nix
    ./nixos/stepai/sops.nix
    ./nixos/stepai/toolchain.nix
  ];

  nixpkgs.overlays = [ inputs.shell-tools-nix.overlays.default ];

  home-manager.users.${username}.imports = [
    ./home/desktop/niri/outputs.nix
    ./home/programs/dev/antigravity-cli.nix
    ./home/programs/dev/d2.nix
    ./home/programs/dev/databases.nix
    ./home/programs/dev/phonedriver.nix
    ./home/shell/ssh.nix
    ./home/stepai/git-credential.nix
    ./home/stepai/git-identity.nix
    ./home/stepai/toolchain.nix
  ];
}
