# pkgs.writeNuApplication: the Nushell counterpart of pkgs.writeShellApplication. It builds a Nushell script as an
# executable with its runtime commands on PATH. Pass either `file` (a script to read) or `text`.
# `substitutions` replaces each key (for example "@mountPoint@") with its value in the script.
# The interpreter is the system's `nushell`; overlays/write-nu-application.nix provides this as pkgs.writeNuApplication.
{
  lib,
  writeTextFile,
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
  writeTextFile {
    inherit name meta;
    executable = true;
    destination = "/bin/${name}";
    text =
      ''
        #!${nushell}/bin/nu --no-config-file
        $env.PATH = ("${lib.makeBinPath runtimeInputs}" | split row ":" | where {|p| $p != ""} | append $env.PATH)
      ''
      + body;
  }
