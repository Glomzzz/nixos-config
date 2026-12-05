{
  config,
  pkgs,
  ...
}: let
  nuApplication = import ../../shell/nu-application.nix {
    inherit pkgs;
    nushell = config.programs.nushell.package;
  };
  # Steam writes a launcher for every installed game and for SteamVR as
  # `Exec=steam steam://rungameid/<appid>` in ~/.local/share/applications, and
  # SteamVR's URI handlers run from steamapps/common. Fuzzel cannot filter by
  # Exec, so this wrapper points XDG_DATA_HOME at a filtered copy of that
  # applications directory. --launch-prefix restores the real XDG_DATA_HOME for
  # launched apps, so they never reference the temporary copy.
  app-launcher = nuApplication {
    name = "app-launcher";
    runtimeInputs = [pkgs.fuzzel pkgs.coreutils pkgs.findutils pkgs.gnugrep];
    text = builtins.replaceStrings ["@env@"] ["${pkgs.coreutils}/bin/env"] (builtins.readFile ./scripts/app-launcher.nu);
  };
in {
  # fuzzel is the launcher and dmenu replacement. Its config is a plain file,
  # dotfiles/fuzzel/fuzzel.ini, linked from the repo; Nix only installs fuzzel.
  # It reads XDG .desktop entries, so anything installed through home.packages shows up without extra wiring.
  home.packages = [pkgs.fuzzel pkgs.papirus-icon-theme app-launcher];
}
