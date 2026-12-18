# Nushell completions for commands the host system provides outside Home Manager: nano, tar,
# man and less come with NixOS and macOS by default, and nix with every host.
_: {
  programs.nushell = {
    commandCompletions = {
      nano.nuScripts = "use";
      tar.nuScripts = "use";
      man.nuScripts = "use";
      less.nuScripts = "source";
      nix.nuScripts = "use";
    };
    # ns <term> searches nixpkgs and returns a package, description and version table.
    nuScriptsModules = [ "modules/nix/nix.nu" ];
  };
}
