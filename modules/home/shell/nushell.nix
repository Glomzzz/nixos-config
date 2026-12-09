{
  config,
  inputs,
  lib,
  pkgs,
  system,
  ...
}: let
  # nixos-unstable has nushell 0.117.0, newer than the nixpkgs pin (0.116.1). system-clipboard
  # gives Ctrl+C/X/V access to the OS clipboard.
  nushell = import ../../nushell-package.nix {inherit pkgs inputs system;};
  repo = "${config.home.homeDirectory}/nixos-config/dotfiles";
  # The ssh wrapper sets SHELL to a POSIX shell for the remote session. Written from Nix because the shell is a store path.
  sshNu = pkgs.writeText "ssh.nu" ''
    # OpenSSH client with a POSIX SHELL for the remote session. The rest argument names the completer in
    # completions.nu: a def hides its command from nushell's completers, so the wrapper has to name one.
    def --wrapped ssh [...rest: string@nu-complete-external] {
        with-env {SHELL: "${pkgs.runtimeShell}"} { ^ssh ...$rest }
    }
  '';
  mkNuDerivation = import ../../../lib/mk-nu-derivation.nix {
    inherit lib;
    nushell = pkgs.nushell;
    system = pkgs.stdenv.hostPlatform.system;
  };
  # just generates its nushell completions for the pinned version, so recipe names and
  # parameters stay in sync with the Justfile.
  justCompletions = mkNuDerivation {
    name = "just-completions.nu";
    path = [pkgs.just];
    script = ''
      ^just --completions nushell | save --raw -f $env.out
    '';
  };
  # niri generates its own nushell completions for the installed version; carapace has no niri completer.
  niriCompletions = mkNuDerivation {
    name = "niri-completions.nu";
    path = [pkgs.niri];
    script = ''
      ^niri completions nushell | save --raw -f $env.out
    '';
  };
  # Installed tools with a module in nu_scripts (flake input nu-scripts). Nushell parses each listed
  # module at every shell start: git adds about 20 ms, jj about 3 ms, and the other 17 about 19 ms together.
  # carapace completes gh. ssh is not listed because the wrapper above takes its name. The "jj git push"
  # extern from the jj module is replaced by the def in dotfiles/nushell/functions/jj.nu, which signs before
  # it pushes; config.nu loads that file after this one. just has its generated extern above.
  nuScriptsCommands = [
    "git"
    "jj"
    "nix"
    "cargo"
    "rg"
    "tar"
    "curl"
    "make"
    "typst"
    "docker"
    "npm"
    "pnpm"
    "man"
    "less"
    "bat"
    "eza"
    "pass"
    "nano"
    "rustup"
  ];
  nuScriptsCompletions = let
    useLine = name: let
      file = "${inputs.nu-scripts}/custom-completions/${name}/${name}-completions.nu";
    in
      assert lib.assertMsg (builtins.pathExists file) "nushell: nu_scripts has no completion module for ${name}"; "use ${file} *\n";
  in
    pkgs.writeText "nu-scripts-completions.nu" (lib.concatMapStrings useLine nuScriptsCommands);
in {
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
    # effect in a new shell without a rebuild. just and niri completions come from their own
    # generators; the nu_scripts modules come from nuScriptsCompletions.
    extraConfig = ''
      source ${justCompletions}
      source ${niriCompletions}
      source ${nuScriptsCompletions}
      # The completer calls carapace and fish, which the packages below install.
      source ${repo}/nushell/completions.nu
      source ${sshNu}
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
  home.packages = [pkgs.fish];
}
