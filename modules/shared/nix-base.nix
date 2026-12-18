# Nix settings that are the same on NixOS and the Mac mini. The GC schedule differs (systemd timer dates on
# NixOS, a launchd interval on the Mac), so each host sets that itself.
{ lib, ... }: {
  nix.settings = {
    experimental-features = [
      "nix-command"
      "flakes"
    ];
    # Keep the normal account out of the root-equivalent trusted-user set.
    trusted-users = lib.mkForce [ "root" ];
  };

  # Keep recent rollback generations instead of deleting everything but the current system.
  # Explicit known-good GC roots survive age-based pruning.
  nix.gc = {
    automatic = true;
    options = "--delete-older-than 30d";
  };
}
