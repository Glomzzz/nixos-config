# Cockpit Tools (`cockpit-tools`): account manager for AI IDEs. Installed on every host that imports the shared dev modules.
{ pkgs, ... }: {
  home.packages = [ pkgs.cockpit-tools ];
}
