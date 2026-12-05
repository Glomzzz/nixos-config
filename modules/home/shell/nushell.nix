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
  # The fish ssh wrapper set SHELL to a POSIX shell for the remote session. Written from Nix because the shell is a store path.
  sshNu = pkgs.writeText "ssh.nu" ''
    # OpenSSH client with a POSIX SHELL for the remote session (the fish ssh wrapper).
    def --wrapped ssh [...rest] {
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
in {
  # Nushell is the interactive shell (kitty). Fish stays the login shell until the phase 6 cutover.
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
    # effect in a new shell without a rebuild. just completions come from the pinned just.
    extraConfig = ''
      source ${justCompletions}
      source ${niriCompletions}
      source ${sshNu}
      source ${repo}/nushell/config.nu
    '';
  };
}
