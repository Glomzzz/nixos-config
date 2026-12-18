{
  pkgs,
  hostname,
  username,
}:
pkgs.writeNuApplication {
  name = "sops-save-yubikey-pin";
  runtimeInputs = [ pkgs.coreutils ];
  file = ./provision.nu;
  substitutions = {
    "@sops@" = "${pkgs.sops}/bin/sops";
    "@pinentry@" = "${pkgs.pinentry-curses}/bin/pinentry-curses";
    "@hostname@" = hostname;
    "@repo@" = "/home/${username}/nixos-secrets";
  };
}
