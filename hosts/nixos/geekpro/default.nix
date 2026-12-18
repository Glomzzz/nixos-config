# The GeekPro-17IRR desktop (nixosConfigurations.geekpro, hostname "geekpro"): the shared NixOS
# host settings, this desktop's hardware, and the modules only this machine uses. The private
# modules used on the desk extend this host from another flake through extendModules (see
# README); everything that is not private lives here.
{ username, ... }: {
  imports = [
    ../shared.nix
    ../../../hardware/geekpro-17irr
    ./nixos/programs/android.nix
    ./nixos/programs/python.nix
    ./nixos/services/cloudflared.nix
    ./nixos/services/openssh.nix
    ./nixos/services/plannotator-inbox.nix
  ];

  home-manager.users.${username}.imports = [
    ./home/desktop/niri/outputs.nix
    ./home/programs/dev/antigravity-cli.nix
    ./home/programs/dev/d2.nix
    ./home/programs/dev/phonedriver.nix
    ./home/shell/ssh.nix
  ];
}
