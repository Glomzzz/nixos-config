# A derivation whose builder is nushell rather than stdenv's bash builder. Use it only for work that needs no stdenv hook:
# copying, generating with a plain program, or text substitution. The builder runs `nu --no-config-file -c SCRIPT`;
# `$env.out` is the output path. Each package in `path` contributes its bin directory to PATH. Nix interpolates store
# paths into SCRIPT as it does for any other builder.
{
  lib,
  nushell,
  system,
}:
{
  name,
  script,
  path ? [ ],
}:
derivation {
  inherit name system;
  builder = "${nushell}/bin/nu";
  args = [
    "--no-config-file"
    "-c"
    script
  ];
  PATH = lib.makeBinPath path;
  HOME = "/homeless-shelter";
}
