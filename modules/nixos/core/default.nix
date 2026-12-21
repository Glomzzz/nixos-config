# Their nushell completions are in modules/home/shell/system-completions.nix.
{ config, lib, ... }:
let
  bash = "/run/current-system/sw/bin/bash";
in
{
  # NixOS now makes /bin a symlink to usr/bin. Follow the current system so
  # garbage collection cannot break a copied Bash binary.
  systemd.tmpfiles.rules = [ "L+ /usr/bin/bash - - - - ${bash}" ];

  # binsh exchanges the old /bin with /.bin.tmp and expects only sh there.
  # A failed exchange cleanup leaves our old Bash link in the staging
  # directory, and each retry creates a nested bin link. Never follow a
  # merged /bin or remove unrelated files. Drop once both hosts have migrated.
  system.activationScripts.binsh.text = lib.mkIf config.environment.createBinSh (
    lib.mkBefore ''
      for dir in /bin /.bin.tmp; do
        if [ -d "$dir" ] && [ ! -L "$dir" ] && [ "$(readlink "$dir/bash")" = '${bash}' ]; then
          rm -- "$dir/bash"
          if [ "$dir" = /.bin.tmp ]; then
            if [ "$(readlink "$dir/bin")" = usr/bin ]; then
              rm -- "$dir/bin"
            fi
            rmdir -- "$dir"
          fi
        fi
      done
    ''
  );

  imports = [
    ./fonts.nix
    ./home-manager.nix
    ./input.nix
    ./locale.nix
    ./networking.nix
    ./nix.nix
  ];
}
