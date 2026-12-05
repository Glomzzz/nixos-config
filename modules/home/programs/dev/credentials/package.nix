{
  pkgs,
  secretsFile,
  nushell ? pkgs.nushell,
}: let
  nuApplication = import ../../../shell/nu-application.nix {inherit pkgs nushell;};
in
  nuApplication {
    name = "user-credentials";
    runtimeInputs = [pkgs.gnupg];
    file = ./credentials.nu;
    substitutions = {
      "@sops@" = "${pkgs.sops}/bin/sops";
      "@secretsFile@" = "${secretsFile}";
    };
  }
