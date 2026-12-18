{
  pkgs,
  secretsFile,
}:
pkgs.writeNuApplication {
  name = "user-credentials";
  runtimeInputs = [ pkgs.gnupg ];
  file = ./credentials.nu;
  substitutions = {
    "@sops@" = "${pkgs.sops}/bin/sops";
    "@secretsFile@" = "${secretsFile}";
  };
}
