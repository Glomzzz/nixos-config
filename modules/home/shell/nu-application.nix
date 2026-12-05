# Builds a nushell script as an executable with its runtime commands on PATH: the nushell
# counterpart of pkgs.writeShellApplication. Pass either `file` (a script to read) or `text`.
# `substitutions` replaces each key (for example "@mountPoint@") with its value in the script.
{
  pkgs,
  nushell,
}: {
  name,
  runtimeInputs ? [],
  file ? null,
  text ? null,
  substitutions ? {},
  meta ? {},
}: let
  raw =
    if text != null
    then text
    else builtins.readFile file;
  body = builtins.replaceStrings (builtins.attrNames substitutions) (builtins.attrValues substitutions) raw;
in
  pkgs.writeTextFile {
    inherit name meta;
    executable = true;
    destination = "/bin/${name}";
    text =
      ''
        #!${nushell}/bin/nu --no-config-file
        $env.PATH = ("${pkgs.lib.makeBinPath runtimeInputs}" | split row ":" | where {|p| $p != ""} | append $env.PATH)
      ''
      + body;
  }
