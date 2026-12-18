# Home Manager modules for the Mac mini only: paths macOS resolves differently from Linux.
{ config, lib, ... }: {
  # The Mac's host name is mac-mini but its flake attribute is macmini, so nh darwin cannot derive the attribute
  # from NH_FLAKE alone.
  programs.nh.darwinFlake = "${config.home.homeDirectory}/nixos-config#darwinConfigurations.macmini";

  # nushell finds its config through $XDG_CONFIG_HOME when the variable is set, and otherwise
  # through the platform directory (~/Library/Application Support/nushell on macOS). A launchd
  # login session has no XDG_CONFIG_HOME, so both paths must lead to the same files: Home Manager
  # writes config.nu and env.nu to ~/.config/nushell (see xdg.enable in modules/home/default.nix),
  # and those two names in the platform directory become symlinks to them here.
  #
  # Only the two files are linked, not the whole directory: nushell keeps its history and vendor
  # autoloads in the platform directory, and this Mac already had them there. An existing
  # config.nu or env.nu that is not our link is renamed to <name>.before-xdg rather than deleted.
  home.activation.linkNushellConfigFiles = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    for name in config.nu env.nu; do
      path="$HOME/Library/Application Support/nushell/$name"
      target="$HOME/.config/nushell/$name"
      if [ -L "$path" ] && [ "$(readlink "$path")" = "$target" ]; then
        continue
      elif [ -L "$path" ]; then
        run rm -f "$path"
      elif [ -f "$path" ]; then
        run mv "$path" "$path.before-xdg"
      fi
      run ln -s "$target" "$path"
    done
  '';
}
