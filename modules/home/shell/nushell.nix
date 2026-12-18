{
  config,
  inputs,
  lib,
  pkgs,
  system,
  ...
}:
let
  # nixpkgs' nushell with system-clipboard (Ctrl+C/X/V reach the OS clipboard) and the reedline patches.
  nushell = import ../../../overlays/nushell/build.nix { inherit pkgs inputs system; };
  repo = "${config.home.homeDirectory}/nixos-config/dotfiles";
  # Each command's completion is declared in the module that installs the command, through the
  # programs.nushell.commandCompletions option below; this file only renders the declarations.
  cfg = config.programs.nushell;
  nuScriptsFile = name: "${inputs.nu-scripts}/custom-completions/${name}/${name}-completions.nu";
  # nuScripts = "source" is for a module whose externs are not exported (curl, less): use imports nothing from it.
  completionLine =
    name: entry:
    let
      file = nuScriptsFile name;
    in
    if entry.file != null then
      "source ${entry.file}\n"
    else
      assert lib.assertMsg (builtins.pathExists file)
        "nushell: nu_scripts has no completion module for ${name}";
      if entry.nuScripts == "source" then "source ${file}\n" else "use ${file} *\n";
  commandNames = lib.attrNames cfg.commandCompletions;
  # The header line lists the declared commands; tests/nushell-completions/run.nu reads it.
  commandCompletionsFile = pkgs.writeText "nushell-command-completions.nu" (
    "# commands: ${lib.concatStringsSep " " commandNames}\n"
    + lib.concatStrings (lib.mapAttrsToList completionLine cfg.commandCompletions)
  );
  nuScriptsModuleLine =
    path:
    let
      file = "${inputs.nu-scripts}/${path}";
    in
    assert lib.assertMsg (builtins.pathExists file) "nushell: nu_scripts has no module ${path}";
    "use ${file} *\n";
  # nu_scripts modules other than completions, declared next to the command they belong to.
  # tests/nushell-completions/run.nu loads this file with --extras.
  mkNuDerivation = import ../../../lib/mk-nu-derivation.nix {
    inherit lib;
    nushell = pkgs.nushell;
    system = pkgs.stdenv.hostPlatform.system;
  };
  # history timing and history top from nu_scripts history-utils query the SQLite history (dotfiles/nushell/config.nu
  # sets the format). The module does not run on nushell 0.117 as published; history-utils.patch fixes it, and the build
  # fails once the patch no longer applies.
  historyUtils = mkNuDerivation {
    name = "history-utils.nu";
    path = [ pkgs.patch ];
    script = ''
      ^patch --output $env.out ${inputs.nu-scripts}/modules/history-utils/mod.nu ${./history-utils.patch}
    '';
  };
  # nu-hooks from nu_scripts. rusty-paths, direnv, toolkit, autojump and startup-times are not loaded: the first three
  # run or put first on PATH code from any checkout entered (direnv is already hooked by Home Manager), autojump is
  # not installed, and startup-times replaces the pre_prompt hooks.
  nuHooksDir = "${inputs.nu-scripts}/nu-hooks/nu-hooks";
  # nuenv-hook.patch makes the hook read .env.nu as raw text on nushell 0.117.
  nuenvHook = mkNuDerivation {
    name = "nuenv-hook.nu";
    path = [ pkgs.patch ];
    script = ''
      ^patch --output $env.out ${nuHooksDir}/nuenv/hook.nu ${./nuenv-hook.patch}
    '';
  };
  nuHooks = ''
    # nuenv: on cd, sources .env.nu only when its sha256 was allowed with nuenv allow (nuenv disallow revokes).
    # The allow list holds hashes only, so allowed content is allowed in any directory.
    use ${nuenvHook} ["nuenv allow" "nuenv disallow"]
    $env.config.hooks.env_change.PWD = (($env.config.hooks.env_change.PWD? | default []) | append (use ${nuenvHook} [setup]; setup))
    # An unknown command lists the three closest executables on PATH.
    $env.config.hooks.command_not_found = source ${nuHooksDir}/command_not_found/did_you_mean.nu
    # dynamic-load: overlays ~/.nu once per shell. ~/.nu links to dotfiles/nushell/overlay (modules/home/dotfiles).
    use ${nuHooksDir}/dynamic-load/dynamic-load.nu
  '';
  extrasFile = pkgs.writeText "nu-scripts-extras.nu" (
    lib.concatMapStrings nuScriptsModuleLine (lib.unique cfg.nuScriptsModules)
    + "use ${historyUtils} *\n"
    + nuHooks
  );
in
{
  options.programs.nushell.nuScriptsModules = lib.mkOption {
    type = lib.types.listOf lib.types.str;
    default = [ ];
    example = [ "modules/nix/nix.nu" ];
    description = "Paths under the nu_scripts flake input, loaded with use … * before dotfiles/nushell/config.nu.";
  };

  options.programs.nushell.commandCompletions = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule {
        options = {
          nuScripts = lib.mkOption {
            type = lib.types.nullOr (
              lib.types.enum [
                "use"
                "source"
              ]
            );
            default = null;
            description = "Load custom-completions/<command>/<command>-completions.nu from the nu_scripts flake input, with use or with source.";
          };
          file = lib.mkOption {
            type = lib.types.nullOr lib.types.path;
            default = null;
            description = "Source this file instead: completions generated by the tool, or a wrapper with its own completer.";
          };
        };
      }
    );
    default = { };
    description = ''
      Nushell completion of an external command, keyed by command name and declared in the module that
      installs the command. Nushell parses every entry at each shell start. Two modules that declare
      different sources for one command fail the build. Commands without an entry complete through
      carapace, then fish (dotfiles/nushell/completions.nu).
    '';
  };

  config = {
    assertions = lib.mapAttrsToList (name: entry: {
      assertion = (entry.nuScripts == null) != (entry.file == null);
      message = "programs.nushell.commandCompletions.${name}: set exactly one of nuScripts and file";
    }) cfg.commandCompletions;
    # Nushell is the interactive and login shell.
    programs.nushell = {
      enable = true;
      package = nushell;
      # Home Manager writes env.nu from this file. The file is copied into the Nix store at build
      # time, so an edit needs a rebuild.
      envFile.source = ../../../dotfiles/nushell/env.nu;
      # Puts home.sessionVariables and home.sessionPath (LESSHISTFILE, MANPAGER, ~/.local/bin, ...)
      # into env.nu, so they reach nushell sessions.
      loadSessionVariables = true;
      # The generated config.nu sources the repo file, so edits to dotfiles/nushell/config.nu take
      # effect in a new shell without a rebuild. The command completions load after completions.nu,
      # because the ssh wrapper names its completer.
      extraConfig = ''
        # The completer calls carapace and fish, which the packages below install.
        source ${repo}/nushell/completions.nu
        source ${commandCompletionsFile}
        source ${extrasFile}
        source ${repo}/nushell/config.nu
      '';
    };
    # Carapace completes the commands nu_scripts does not cover. The completer in
    # dotfiles/nushell/completions.nu falls back to fish's completion engine when carapace has no
    # candidates. fish is installed for that engine only; it is not the login shell.
    programs.carapace = {
      enable = true;
      # Carapace is called only by the completer in completions.nu. Its own shell integrations would add a
      # second nushell completer (with get-env, set-env and unset-env commands) or change bash, zsh and fish.
      enableNushellIntegration = false;
      enableBashIntegration = false;
      enableZshIntegration = false;
      enableFishIntegration = false;
    };
    home.packages = [ pkgs.fish ];
  };
}
